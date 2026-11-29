// Verifies a Google Play purchase for the Energy Auditor app and records it.
// Called by the Android app after a purchase and when it restores past
// purchases.
//
// POST { productId, purchaseToken }  (user JWT required)
//   plan_basic | plan_standard | plan_premium     a plan (₹199 / ₹449 / ₹499)
//   plan_<tier>_offPP                              the same plan at PP% off; accepted only
//                                                  from a learner who applied a coupon of that tier
//   up_basic_standard | up_basic_premium | up_standard_premium
//                                                  an upgrade, priced at the difference
//   paper_N, paper_N_offPP                         the old per-paper products (earlier app
//                                                  versions and restores); a paper buyer has Premium
// -> { tier: 0-3, papers: number[] }
//
// Secrets: GOOGLE_PLAY_SA_JSON (Play Console service account key JSON).
// SUPABASE_URL / SUPABASE_ANON_KEY / SUPABASE_SERVICE_ROLE_KEY are built in.
import { createClient } from "npm:@supabase/supabase-js@2.45.4";
import { reportPayment } from "../_shared/calecute.ts";

const PACKAGE = "com.calecutech.energyauditor";
const PAPER = /^paper_([1-4])(?:_off(10|25|50|75|90|99))?$/;
const PLAN = /^plan_(basic|standard|premium)(?:_off(10|25|50|75|90|99))?$/;
const UPGRADE = /^up_(basic|standard)_(standard|premium)$/;
const TIER: Record<string, number> = { basic: 1, standard: 2, premium: 3 };

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
}

function b64url(data: ArrayBuffer | string) {
  const bytes = typeof data === "string" ? new TextEncoder().encode(data) : new Uint8Array(data);
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

async function googleToken(sa: { client_email: string; private_key: string }) {
  const now = Math.floor(Date.now() / 1000);
  const header = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = b64url(JSON.stringify({
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/androidpublisher",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }));
  const pem = sa.private_key.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${header}.${claims}`));
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: `${header}.${claims}.${b64url(sig)}`,
    }),
  });
  if (!res.ok) throw new Error(`google token ${res.status}`);
  return (await res.json()).access_token as string;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "POST only" }, 405);

  const url = Deno.env.get("SUPABASE_URL")!;
  const auth = req.headers.get("Authorization") ?? "";
  const userClient = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: auth } },
  });
  const { data: { user } } = await userClient.auth.getUser();
  if (!user) return json({ error: "Sign in first" }, 401);

  let body: { productId?: string; purchaseToken?: string };
  try {
    body = await req.json();
  } catch {
    return json({ error: "Bad request" }, 400);
  }
  const productId = body.productId ?? "";
  const paper = PAPER.exec(productId);
  const plan = PLAN.exec(productId);
  const up = UPGRADE.exec(productId);
  const token = body.purchaseToken ?? "";
  if ((!paper && !plan && !up) || token.length < 10 || token.length > 4096) return json({ error: "Bad request" }, 400);
  if (up && TIER[up[1]] >= TIER[up[2]]) return json({ error: "Bad request" }, 400);

  const saJson = Deno.env.get("GOOGLE_PLAY_SA_JSON");
  if (!saJson) return json({ error: "Purchases are not set up yet" }, 503);

  const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

  // A token already recorded for someone else is never moved.
  const { data: owner } = await admin.rpc("em_play_token_owner", { p_token: token });
  if (owner && owner !== user.id) return json({ error: "This purchase belongs to another account" }, 409);

  let access: string;
  try {
    access = await googleToken(JSON.parse(saJson));
  } catch {
    return json({ error: "Purchases are not set up yet" }, 503);
  }
  const base = `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${PACKAGE}` +
    `/purchases/products/${productId}/tokens/${encodeURIComponent(token)}`;
  const res = await fetch(base, { headers: { Authorization: `Bearer ${access}` } });
  if (!res.ok) return json({ error: "Purchase not found" }, 400);
  const p = await res.json();
  if (p.purchaseState !== 0) return json({ error: "Purchase is not complete" }, 402);
  if (p.obfuscatedExternalAccountId && p.obfuscatedExternalAccountId !== user.id) {
    return json({ error: "This purchase belongs to another account" }, 409);
  }

  const time = p.purchaseTimeMillis ? new Date(Number(p.purchaseTimeMillis)).toISOString() : null;
  const { data: recorded, error } = paper
    ? await admin.rpc("em_record_play_purchase", {
      p_user: user.id,
      p_token: token,
      p_product: productId,
      p_section: Number(paper[1]),
      p_order: p.orderId ?? null,
      p_time: time,
      p_pct: paper[2] ? Number(paper[2]) : 0,
    })
    : await admin.rpc("em_record_plan_purchase", {
      p_user: user.id,
      p_token: token,
      p_product: productId,
      p_tier: plan ? TIER[plan[1]] : TIER[up![2]],
      p_from: up ? TIER[up[1]] : 0,
      p_order: p.orderId ?? null,
      p_time: time,
      p_pct: plan && plan[2] ? Number(plan[2]) : 0,
    });
  if (error) {
    // P0001 carries a readable reason (e.g. discount not applied to this account).
    return json({ error: error.code === "P0001" ? error.message : "Could not save purchase" }, error.code === "P0001" ? 409 : 500);
  }
  // A paper purchase returns the papers (older app versions read them);
  // every purchase returns the plan.
  const papers = paper ? (recorded as number[] | null) ?? [] : [];
  const { data: tier } = paper ? await admin.rpc("em_plan_of", { p_user: user.id }) : { data: recorded };

  // Referral reward for whoever invited this learner (10%, paid monthly).
  if (!paper) await reportPayment({ userId: user.id, orderId: p.orderId ?? null, productId, paidAt: time });

  // Unacknowledged purchases are refunded by Google after 3 days.
  if (p.acknowledgementState === 0) {
    await fetch(`${base}:acknowledge`, {
      method: "POST",
      headers: { Authorization: `Bearer ${access}`, "Content-Type": "application/json" },
      body: "{}",
    });
  }

  return json({ tier: tier ?? 0, papers });
});
