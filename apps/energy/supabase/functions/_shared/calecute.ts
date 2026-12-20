// Reports a verified Play purchase to the shared Calecute referral scheme
// (docs/referral-architecture.md, POST /payments) so whoever invited this
// learner earns 10% of it, paid monthly. Never blocks or fails a purchase.
//
// Secret: CALECUTE_SERVER_KEY (sk_live_… for recallio-energy-manager). Unset
// means nothing is reported.
//
// Play does not return the price, so it comes from the price list below
// (vivek, 2026-11-29, docs/recallio/PRICING.md). The amount the referral is
// worked on is the price less 18% GST (inside the price) and Google's 15%
// service fee.
const PRICE_PAISE: Record<string, number> = {
  plan_basic: 19900,
  plan_standard: 44900,
  plan_premium: 49900,
  up_basic_standard: 25000,
  up_basic_premium: 30000,
  up_standard_premium: 5000,
};
const PLAY_FEE_BPS = 1500;

/** Gross, GST and fee in paise for a Play product id, or null when unpriced (old paper products). */
export function playAmounts(productId: string): { grossPaise: number; gstPaise: number; gatewayFeePaise: number } | null {
  const m = /^(plan_(?:basic|standard|premium)|up_[a-z]+_[a-z]+)(?:_off(\d{2}))?$/.exec(productId);
  const list = m ? PRICE_PAISE[m[1]] : undefined;
  if (!list) return null;
  const grossPaise = Math.round((list * (100 - (m![2] ? Number(m![2]) : 0))) / 100);
  const gstPaise = Math.round((grossPaise * 18) / 118);
  const gatewayFeePaise = Math.round((grossPaise * PLAY_FEE_BPS) / 10000);
  return { grossPaise, gstPaise, gatewayFeePaise };
}

export async function reportPayment(input: { userId: string; orderId: string | null; productId: string; paidAt: string | null }) {
  const key = Deno.env.get("CALECUTE_SERVER_KEY");
  const amounts = playAmounts(input.productId);
  if (!key || !amounts || !input.orderId || amounts.grossPaise <= 0) return;
  const base = Deno.env.get("CALECUTE_API_URL") ?? "https://api.calecutech.com/api/v1";
  try {
    await fetch(`${base}/payments`, {
      method: "POST",
      headers: { "Content-Type": "application/json", "X-Api-Key": key, "Idempotency-Key": `play-${input.orderId}` },
      body: JSON.stringify({
        externalRef: `play:${input.orderId}`,
        customerExternalRef: input.userId,
        ...amounts,
        paidAt: input.paidAt ?? new Date().toISOString(),
      }),
      signal: AbortSignal.timeout(5000),
    });
  } catch {
    // The reward is a side effect; the purchase is already saved.
  }
}
