/**
 * PUT /api/v1/members/{externalRef}/rate — give a chosen partner their own rate
 *
 * Everyone earns the product's user rate (10%). The owner can give a partner
 * (a teacher, a YouTuber) a higher one from the product's admin, e.g. 2000 bps
 * = 20%; it then applies to every payment their friends make. `null` returns
 * them to the default. SERVER key only, and only for the key's own product's
 * members (app.set_member_rate, drizzle/0011). Applies to payments recorded
 * from now on; earlier rewards keep the rate they were earned at.
 */
import { z } from "zod";
import { sql } from "drizzle-orm";
import type { NextRequest } from "next/server";
import { handler, preflight, type RouteContext } from "@/lib/http";
import { ok, serviceRoute } from "@/lib/route";
import { ApiError } from "@/lib/errors";
import { RULES } from "@/lib/ratelimit";
import { parseBody } from "@/lib/validation";
import { findMember } from "@/lib/members";
import { MAX_CUSTOM_RATE_BPS, rateBpsFor } from "@/lib/referral";

export const dynamic = "force-dynamic";

const bodySchema = z.object({
  rateBps: z.number().int().min(0).max(MAX_CUSTOM_RATE_BPS).nullable(),
});

export const PUT = handler(async (request: NextRequest, context: RouteContext) => {
  const { externalRef } = await (
    context as unknown as { params: Promise<{ externalRef: string }> }
  ).params;
  const ref = decodeURIComponent(externalRef ?? "").trim();
  if (!ref || ref.length > 120) throw new ApiError("VALIDATION_FAILED", "Bad member reference");

  return serviceRoute(
    { name: "members.rate.write", kinds: ["server"], limit: RULES.write },
    async (ctx) => {
      const body = await parseBody(ctx.request, bodySchema);
      const member = await findMember(ctx.tx, ctx.product!, ref);
      if (!member) throw new ApiError("NOT_FOUND", "No member with that reference");
      await ctx.tx.execute(sql`SELECT app.set_member_rate(${member.agentId}, ${body.rateBps}::smallint)`);
      return ok(ctx, {
        saved: true,
        code: member.agentCode,
        customRateBps: body.rateBps,
        rateBps: rateBpsFor("USER", ctx.product, body.rateBps),
      });
    },
  )(request);
});

export const OPTIONS = preflight;
