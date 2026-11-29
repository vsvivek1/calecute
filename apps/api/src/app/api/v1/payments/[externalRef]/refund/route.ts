/**
 * POST /api/v1/payments/{externalRef}/refund
 *
 * The product refunded a payment: cancel the referrer's commission on it if it
 * has not been paid out yet (ACCRUED or APPROVED; an APPROVED one leaves its
 * unpaid batch). SERVER key only, scoped to the key's own product through
 * app.cancel_payment_commission (drizzle/0010). Safe to repeat.
 *
 * A commission already paid stays paid; the 15-day hold before a USER-tier
 * payout (lib/referral.ts) is what keeps that case rare.
 */
import { sql } from "drizzle-orm";
import type { NextRequest } from "next/server";
import { handler, preflight, type RouteContext } from "@/lib/http";
import { ok, serviceRoute } from "@/lib/route";
import { ApiError } from "@/lib/errors";
import { RULES } from "@/lib/ratelimit";

export const dynamic = "force-dynamic";

export const POST = handler(async (request: NextRequest, context: RouteContext) => {
  const { externalRef } = await (
    context as unknown as { params: Promise<{ externalRef: string }> }
  ).params;
  const ref = decodeURIComponent(externalRef ?? "").trim();
  if (!ref || ref.length > 120) throw new ApiError("VALIDATION_FAILED", "Bad payment reference");

  return serviceRoute(
    { name: "payments.refund", kinds: ["server"], limit: RULES.service },
    async (ctx) => {
      const rows = (await ctx.tx.execute(
        sql`SELECT app.cancel_payment_commission(${ref}) AS n`,
      )) as unknown as { n: number }[];
      return ok(ctx, { externalRef: ref, commissionsCancelled: Number(rows[0]?.n ?? 0) });
    },
  )(request);
});

export const OPTIONS = preflight;
