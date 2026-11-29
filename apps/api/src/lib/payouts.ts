/**
 * Opening a monthly payout batch: the one place that decides which accrued
 * commission is released. Used by the SUPER_ADMIN route and by the monthly
 * cron (app/api/v1/cron/payout-batch).
 *
 *   SELLER   PAN verified and mobile confirmed, as the published terms say.
 *   USER     PAN verified, a UPI id or bank account on file, the commission
 *            older than the refund hold, and the member's releasable total at
 *            least the minimum. Below the minimum it stays ACCRUED and is
 *            picked up by a later month.
 */
import { sql } from "drizzle-orm";
import type { ScopedDb } from "@/db/rls";
import { payoutBatches } from "@/db/schema";
import { USER_PAYOUT_HOLD_DAYS, USER_PAYOUT_MIN_PAISE } from "./referral";

export { periodOf, previousPeriod } from "./referral";

export type OpenBatchResult =
  | { created: false; reason: string }
  | {
      created: true;
      batch: { id: number; period: string; status: string };
      commissionCount: number;
      totalNetPaise: number;
    };

export async function openPayoutBatch(
  tx: ScopedDb,
  period: string,
  note: string | null,
): Promise<OpenBatchResult> {
  const [batch] = await tx
    .insert(payoutBatches)
    .values({ period, note })
    .onConflictDoNothing({ target: payoutBatches.period })
    .returning();

  if (!batch) return { created: false, reason: "A batch already exists for that period" };

  // The conditions live in SQL rather than in a loop so the set is consistent.
  const attached = (await tx.execute(sql`
    WITH eligible AS (
      SELECT c.id, c.agent_id, c.net_commission_paise, a.tier
        FROM commissions c
        JOIN agents a ON a.id = c.agent_id
        LEFT JOIN payout_profiles pp ON pp.agent_id = a.id
       WHERE c.status = 'ACCRUED'
         AND c.payout_batch_id IS NULL
         AND pp.pan_status = 'VERIFIED'
         AND (
           (a.tier IS DISTINCT FROM 'USER' AND a.mobile_verified_at IS NOT NULL)
           OR (
             a.tier = 'USER'
             AND (pp.upi_id IS NOT NULL OR pp.bank_account_ciphertext IS NOT NULL)
             AND c.accrued_at <= now() - make_interval(days => ${USER_PAYOUT_HOLD_DAYS})
           )
         )
    ),
    released AS (
      SELECT e.id FROM eligible e
       WHERE e.tier IS DISTINCT FROM 'USER'
          OR e.agent_id IN (
            SELECT agent_id FROM eligible WHERE tier = 'USER'
             GROUP BY agent_id
            HAVING sum(net_commission_paise) >= ${USER_PAYOUT_MIN_PAISE}
          )
    )
    UPDATE commissions c
       SET payout_batch_id = ${batch.id}, status = 'APPROVED'
      FROM released r
     WHERE c.id = r.id
    RETURNING c.id, c.net_commission_paise
  `)) as unknown as { id: number; net_commission_paise: string | number }[];

  return {
    created: true,
    batch: { id: batch.id, period: batch.period, status: batch.status },
    commissionCount: attached.length,
    totalNetPaise: attached.reduce((sum, row) => sum + Number(row.net_commission_paise), 0),
  };
}
