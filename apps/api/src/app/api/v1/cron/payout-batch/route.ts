/**
 * GET /api/v1/cron/payout-batch — the monthly payout run (vivek, 2026-11-29)
 *
 * Vercel Cron calls this on the 1st of every month (apps/api/vercel.json). It
 * opens the batch for the month just ended with the same rules as the admin
 * route (lib/payouts.ts), so by the 5th the admin page lists who to pay and
 * how much. Paying and "Mark paid" stay with a SUPER_ADMIN: nothing here moves
 * money. Running twice for a month is harmless; the second call finds the
 * batch and does nothing.
 *
 * Authorised only by `Authorization: Bearer $CRON_SECRET`. With no secret
 * configured the route refuses every call.
 */
import { timingSafeEqual } from "node:crypto";
import type { NextRequest } from "next/server";
import { handler, json, preflight } from "@/lib/http";
import { ApiError } from "@/lib/errors";
import { env } from "@/lib/env";
import { withRls } from "@/db/rls";
import { auditLog } from "@/db/schema";
import { openPayoutBatch, previousPeriod } from "@/lib/payouts";

export const dynamic = "force-dynamic";

function authorised(request: NextRequest): boolean {
  const secret = env().CRON_SECRET;
  if (!secret) return false;
  const given = Buffer.from(request.headers.get("authorization") ?? "");
  const want = Buffer.from(`Bearer ${secret}`);
  return given.length === want.length && timingSafeEqual(given, want);
}

export const GET = handler(async (request) => {
  if (!authorised(request)) throw new ApiError("UNAUTHENTICATED", "Cron secret required");

  const period = previousPeriod(new Date());
  const result = await withRls({ userId: null, role: "SUPER_ADMIN" }, async (tx) => {
    const opened = await openPayoutBatch(tx, period, "Opened by the monthly cron");
    if (opened.created) {
      await tx.insert(auditLog).values({
        actorUserId: null,
        actorRole: "SUPER_ADMIN",
        action: "payout_batch.created",
        entityType: "payout_batch",
        entityId: String(opened.batch.id),
        after: {
          period,
          commissionCount: opened.commissionCount,
          totalPaise: opened.totalNetPaise,
          by: "cron",
        },
      });
    }
    return opened;
  });

  return json(request, { period, ...result });
});

export const OPTIONS = preflight;
