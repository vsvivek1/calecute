/**
 * GET /api/v1/members/{externalRef}/payout-profile — masked payout details
 * PUT /api/v1/members/{externalRef}/payout-profile — save PAN and/or UPI id
 *
 * How an app member (USER tier) gives the details a monthly payout needs,
 * from inside the app they already use. SERVER key only: a PAN never passes
 * through a key that ships inside an app. The key reaches payout_profiles only
 * through app.member_payout_profile / app.save_member_payout_profile
 * (drizzle/0010), which are scoped to its own product's members.
 *
 * The PAN is handled exactly as in /payouts/profile: validated, fingerprinted,
 * encrypted, last four kept for the mask, never logged or returned. A SUPER_ADMIN
 * verifies it on the admin payouts page before any payout is released.
 */
import { z } from "zod";
import { sql } from "drizzle-orm";
import type { NextRequest } from "next/server";
import { handler, preflight, type RouteContext } from "@/lib/http";
import { ok, serviceRoute, type ServiceContext } from "@/lib/route";
import { ApiError } from "@/lib/errors";
import { RULES } from "@/lib/ratelimit";
import { parseBody, panSchema } from "@/lib/validation";
import { encryptPii, fingerprintPii, lastFourOfPan, maskPan } from "@/lib/crypto";
import { findMember, memberStats } from "@/lib/members";
import {
  PAYOUT_DAY_OF_MONTH,
  USER_PAYOUT_HOLD_DAYS,
  USER_PAYOUT_MIN_PAISE,
} from "@/lib/referral";

export const dynamic = "force-dynamic";

async function refOf(context: RouteContext): Promise<string> {
  const { externalRef } = await (
    context as unknown as { params: Promise<{ externalRef: string }> }
  ).params;
  const ref = decodeURIComponent(externalRef ?? "").trim();
  if (!ref || ref.length > 120) throw new ApiError("VALIDATION_FAILED", "Bad member reference");
  return ref;
}

async function memberOf(ctx: ServiceContext, ref: string) {
  const member = await findMember(ctx.tx, ctx.product!, ref);
  if (!member) throw new ApiError("NOT_FOUND", "No member with that reference");
  return member;
}

async function profileBody(ctx: ServiceContext, agentId: number) {
  const rows = (await ctx.tx.execute(sql`
    SELECT pan_status, pan_last4, upi_id, updated_at FROM app.member_payout_profile(${agentId})
  `)) as unknown as {
    pan_status: string;
    pan_last4: string | null;
    upi_id: string | null;
    updated_at: string | Date | null;
  }[];
  const p = rows[0];
  const stats = await memberStats(ctx.tx, agentId);
  const panStatus = p?.pan_status ?? "NOT_SUBMITTED";
  const reasons = [
    ...(panStatus === "VERIFIED" ? [] : ["PAN_NOT_VERIFIED"]),
    ...(p?.upi_id ? [] : ["UPI_MISSING"]),
  ];
  return {
    pan: maskPan(p?.pan_last4 ?? null),
    panStatus,
    upiId: p?.upi_id ?? null,
    payout: {
      ready: reasons.length === 0,
      reasons,
      minimumPaise: USER_PAYOUT_MIN_PAISE,
      holdDays: USER_PAYOUT_HOLD_DAYS,
      payoutDayOfMonth: PAYOUT_DAY_OF_MONTH,
      pendingPaise: stats.earnings.pendingPaise,
      paidPaise: stats.earnings.paidPaise,
    },
    updatedAt: p?.updated_at ?? null,
  };
}

export const GET = handler(async (request: NextRequest, context: RouteContext) => {
  const ref = await refOf(context);
  return serviceRoute(
    { name: "members.payoutProfile.read", kinds: ["server"], limit: RULES.service },
    async (ctx) => {
      const member = await memberOf(ctx, ref);
      return ok(ctx, await profileBody(ctx, member.agentId));
    },
  )(request);
});

const putSchema = z
  .object({
    pan: panSchema.optional(),
    upiId: z
      .string()
      .trim()
      .regex(/^[\w.\-]{2,64}@[a-zA-Z]{2,32}$/, "Enter a valid UPI id")
      .optional(),
  })
  .refine((v) => Boolean(v.pan || v.upiId), {
    message: "Send a PAN, a UPI id, or both",
    path: ["pan"],
  });

export const PUT = handler(async (request: NextRequest, context: RouteContext) => {
  const ref = await refOf(context);
  return serviceRoute(
    { name: "members.payoutProfile.write", kinds: ["server"], limit: RULES.write },
    async (ctx) => {
      const body = await parseBody(ctx.request, putSchema);
      const member = await memberOf(ctx, ref);

      const cipher = body.pan ? encryptPii(body.pan) : null;
      const fingerprint = body.pan ? fingerprintPii(body.pan) : null;
      const last4 = body.pan ? lastFourOfPan(body.pan) : null;

      try {
        await ctx.tx.execute(sql`
          SELECT app.save_member_payout_profile(
            ${member.agentId}, ${cipher}, ${fingerprint}, ${last4}, ${body.upiId ?? null}
          )
        `);
      } catch (error) {
        const text = error instanceof Error ? `${error.message} ${String((error as { cause?: unknown }).cause ?? "")}` : "";
        if (text.includes("PAN_ALREADY_USED") || text.includes("payout_profiles_pan_fingerprint_idx")) {
          throw new ApiError(
            "PAN_ALREADY_USED",
            "This PAN is already registered to another account. One account per PAN.",
          );
        }
        throw error;
      }

      return ok(ctx, {
        saved: true,
        ...(await profileBody(ctx, member.agentId)),
        note: "PAN is checked by Calecute before the first payout.",
      });
    },
  )(request);
});

export const OPTIONS = preflight;
