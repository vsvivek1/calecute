import 'server-only';

/**
 * Calecute "Invite friends & get rewards" (shared referral scheme, see
 * docs/referral-architecture.md). Product slug: recallio-energy-manager.
 *
 * The key stays on the server. With no key set every call returns null and
 * the invite card hides itself, so the app works before the key exists.
 */
const KEY = process.env.CALECUTE_API_KEY;
/** PAN, UPI and payments need a SERVER key (sk_live_…). Falls back to KEY when that already is one. */
const SERVER_KEY = process.env.CALECUTE_SERVER_KEY ?? KEY;
const BASE = process.env.CALECUTE_API_URL ?? 'https://api.calecutech.com/api/v1';

export type Member = {
  code: string;
  link: string;
  whatsappShareUrl: string;
  qrUrl: string;
  stats: {
    friendsJoined: number;
    payingFriends: number;
    diamonds: number;
    earnings: { pendingPaise: number; paidPaise: number; lifetimePaise: number; currency: string };
  };
  product: { slug: string; name: string; isFree: boolean; userRateBps: number };
};

export const referralEnabled = () => Boolean(KEY);

async function call<T>(path: string, init: RequestInit = {}, key = KEY): Promise<T | null> {
  if (!key) return null;
  try {
    const res = await fetch(`${BASE}${path}`, {
      ...init,
      headers: { 'Content-Type': 'application/json', 'X-Api-Key': key, ...(init.headers ?? {}) },
      cache: 'no-store',
    });
    if (!res.ok) return null;
    return (await res.json()) as T;
  } catch {
    // The referral scheme must never break studying.
    return null;
  }
}

/** Creates (or returns) the signed-in user's invite code. Idempotent. */
export function ensureMember(u: { id: string; name: string | null; email: string | null; avatar: string | null }) {
  return call<Member>('/members', {
    method: 'POST',
    body: JSON.stringify({ externalRef: u.id, name: u.name ?? u.email ?? 'Student', email: u.email, pictureUrl: u.avatar }),
  });
}

const CODE = /^[A-Z0-9-]{3,40}$/;

/** First code wins; the API refuses self-referral and repeat claims. */
export function claimReferral(u: { id: string; name: string | null }, code: string) {
  const agentCode = code.trim().toUpperCase();
  if (!CODE.test(agentCode)) return Promise.resolve(null);
  return call('/attribution/claim', {
    method: 'POST',
    headers: { 'Idempotency-Key': `join-${u.id}` },
    body: JSON.stringify({
      customerExternalRef: u.id,
      customerName: u.name ?? 'Student',
      agentCode,
      source: 'referral_link',
    }),
  });
}

export type PayoutProfile = {
  pan: string | null;
  panStatus: string;
  upiId: string | null;
  payout: {
    ready: boolean;
    reasons: string[];
    minimumPaise: number;
    holdDays: number;
    payoutDayOfMonth: number;
    pendingPaise: number;
    paidPaise: number;
  };
};

/** What Calecute holds for the payout, masked (never the PAN itself). */
export function payoutProfile(userId: string) {
  return call<PayoutProfile>(`/members/${encodeURIComponent(userId)}/payout-profile`, {}, SERVER_KEY);
}

const PAN = /^[A-Z]{5}[0-9]{4}[A-Z]$/;
const UPI = /^[\w.\-]{2,64}@[a-zA-Z]{2,32}$/;

/** Save PAN and/or UPI id for monthly payouts. Returns an error message, or null when saved. */
export async function savePayoutProfile(userId: string, input: { pan?: string; upiId?: string }): Promise<string | null> {
  if (!SERVER_KEY) return 'Payouts are not switched on yet.';
  const pan = input.pan?.trim().toUpperCase() || undefined;
  const upiId = input.upiId?.trim() || undefined;
  if (!pan && !upiId) return 'Enter your PAN or UPI id.';
  if (pan && !PAN.test(pan)) return 'Enter a valid PAN, like ABCDE1234F.';
  if (upiId && !UPI.test(upiId)) return 'Enter a valid UPI id, like name@okaxis.';
  try {
    const res = await fetch(`${BASE}/members/${encodeURIComponent(userId)}/payout-profile`, {
      method: 'PUT',
      headers: { 'Content-Type': 'application/json', 'X-Api-Key': SERVER_KEY },
      body: JSON.stringify({ pan, upiId }),
      cache: 'no-store',
    });
    if (res.ok) return null;
    const body = (await res.json().catch(() => null)) as { error?: { code?: string } } | null;
    if (body?.error?.code === 'PAN_ALREADY_USED') return 'This PAN is already used by another account.';
    return 'Could not save. Please try again.';
  } catch {
    return 'Could not save. Please try again.';
  }
}
