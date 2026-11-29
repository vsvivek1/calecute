/**
 * GET  /api/v1/admin/payout-batches — list
 * POST /api/v1/admin/payout-batches — open a batch for a month
 *
 * A batch gathers every releasable commission for a period. The rules are in
 * lib/payouts.ts. The monthly cron opens the same batch on the 1st.
 */
import { z } from "zod";
import { desc } from "drizzle-orm";
import { handler, preflight } from "@/lib/http";
import { authedRoute, ok } from "@/lib/route";
import { SUPER_ONLY, ADMIN_ROLES } from "@/lib/auth/context";
import { parseBody } from "@/lib/validation";
import { RULES } from "@/lib/ratelimit";
import { payoutBatches } from "@/db/schema";
import { openPayoutBatch } from "@/lib/payouts";
import { record } from "@/lib/audit";
import { withIdempotency } from "@/lib/idempotency";

export const dynamic = "force-dynamic";

export const GET = handler(
  authedRoute({ name: "admin.payoutBatches.list", roles: ADMIN_ROLES }, async (ctx) => {
    const rows = await ctx.tx
      .select()
      .from(payoutBatches)
      .orderBy(desc(payoutBatches.period))
      .limit(60);
    return ok(ctx, { data: rows });
  }),
);

const bodySchema = z.object({
  /** Calendar month, YYYY-MM. */
  period: z.string().regex(/^\d{4}-(0[1-9]|1[0-2])$/),
  note: z.string().trim().max(500).nullish(),
});

export const POST = handler(
  authedRoute(
    { name: "admin.payoutBatches.create", roles: SUPER_ONLY, limit: RULES.write },
    async (ctx) => {
      const body = await parseBody(ctx.request, bodySchema);

      // The generic is stated because the two branches return different shapes.
      const outcome = await withIdempotency<Record<string, unknown>>(
        {
          key: ctx.request.headers.get("idempotency-key"),
          endpoint: "POST /api/v1/admin/payout-batches",
          userId: ctx.actor.userId,
          requestBody: body,
        },
        async () => {
          const opened = await openPayoutBatch(ctx.tx, body.period, body.note ?? null);
          if (!opened.created) {
            return { status: 200, body: { created: false, reason: opened.reason } };
          }
          const { batch, commissionCount, totalNetPaise } = opened;

          await record(ctx.tx, {
            request: ctx.request,
            actor: ctx.actor,
            action: "payout_batch.created",
            entityType: "payout_batch",
            entityId: batch.id,
            after: {
              period: batch.period,
              commissionCount,
              totalPaise: totalNetPaise,
            },
          });

          return {
            status: 201,
            body: {
              created: true,
              batch: { id: batch.id, period: batch.period, status: batch.status },
              commissionCount,
              totalNetPaise,
            },
          };
        },
      );

      return ok(ctx, outcome.body, outcome.status);
    },
  ),
);

export const OPTIONS = preflight;
