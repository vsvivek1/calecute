import { redirect } from 'next/navigation';
import { getUser } from '@/lib/data';
import { ensureMember, payoutProfile, savePayoutProfile } from '@/lib/referral';
import CopyLink from '@/components/CopyLink';

export const dynamic = 'force-dynamic';

const rupees = (p: number) => `₹${(p / 100).toLocaleString('en-IN', { maximumFractionDigits: 2 })}`;

/** Save PAN / UPI for monthly payouts. The PAN goes straight to Calecute; nothing is kept here. */
async function savePayout(formData: FormData) {
  'use server';
  const user = await getUser();
  if (!user) redirect('/');
  const error = await savePayoutProfile(user.id, {
    pan: String(formData.get('pan') ?? ''),
    upiId: String(formData.get('upi') ?? ''),
  });
  redirect(error ? `/invite?payout_error=${encodeURIComponent(error)}` : '/invite?payout_saved=1');
}

/** "Invite friends & get rewards": the shared Calecute referral scheme. */
export default async function Invite({ searchParams }: { searchParams: Promise<Record<string, string | undefined>> }) {
  const user = await getUser();
  if (!user) redirect('/');
  const [m, payout, sp] = await Promise.all([ensureMember(user), payoutProfile(user.id), searchParams]);

  if (!m) {
    return (
      <div className="card">
        <h1>Invite friends &amp; get rewards</h1>
        <p className="sub">Invites are not switched on yet. Please check back soon.</p>
      </div>
    );
  }

  const s = m.stats;
  return (
    <>
      <h1>Invite friends &amp; get rewards</h1>
      <p className="sub">
        Earn {m.product.userRateBps / 100}% of every payment your friends make, for life. Paid to your UPI every month.
      </p>
      <div className="card invite">
        <div>
          <p className="label">Your code</p>
          <p className="code">{m.code}</p>
          <CopyLink link={m.link} />
          <p style={{ marginTop: 12 }}>
            <a className="btn btn-primary" href={m.whatsappShareUrl} target="_blank" rel="noreferrer">
              Share on WhatsApp
            </a>
          </p>
        </div>
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img src={m.qrUrl} alt="QR code for your invite link" width={160} height={160} />
      </div>
      <div className="stats">
        <div className="card mini"><p className="big">{s.friendsJoined}</p><p>friends joined</p></div>
        <div className="card mini"><p className="big">{s.payingFriends}</p><p>paying friends</p></div>
        <div className="card mini"><p className="big">💎 {s.diamonds}</p><p>diamonds</p></div>
        <div className="card mini"><p className="big">{rupees(s.earnings.lifetimePaise)}</p><p>earned so far</p></div>
      </div>
      {payout && (
        <div className="card">
          <h2>Get paid</h2>
          <p className="sub">
            Waiting: {rupees(payout.payout.pendingPaise)} · Paid: {rupees(payout.payout.paidPaise)}
          </p>
          <p>
            Rewards are paid by the {payout.payout.payoutDayOfMonth}th of every month to your UPI once they reach{' '}
            {rupees(payout.payout.minimumPaise)}. A reward waits {payout.payout.holdDays} days in case of a refund.
            Smaller amounts carry over. 2% TDS is cut as the law needs (Section 194H).
          </p>
          <p>
            PAN: {payout.pan ?? 'not given'}
            {payout.pan ? ` (${payout.panStatus === 'VERIFIED' ? 'verified' : payout.panStatus === 'REJECTED' ? 'rejected, please enter again' : 'being checked'})` : ''}
            {' · '}UPI: {payout.upiId ?? 'not given'}
          </p>
          {sp.payout_saved && <p className="note">Saved. Thank you.</p>}
          {sp.payout_error && <p className="note" role="alert">{sp.payout_error}</p>}
          <form action={savePayout} className="payout-form">
            <label>
              PAN (needed by law for TDS)
              <input name="pan" autoComplete="off" placeholder={payout.pan ? 'Enter again to change' : 'ABCDE1234F'} maxLength={10} />
            </label>
            <label>
              UPI id
              <input name="upi" autoComplete="off" placeholder={payout.upiId ?? 'name@okaxis'} maxLength={100} />
            </label>
            <button className="btn btn-primary" type="submit">Save</button>
          </form>
          <p className="note">
            Calecute Technologies (OPC) Pvt Ltd. No joining fee, ever. We never ask for OTP, card number or UPI PIN.
          </p>
        </div>
      )}
      <p className="note">
        See everyone&apos;s rewards on the <a href="https://calecutech.com/rewards">public leaderboard</a>.
        Terms and payouts are handled by Calecute Technologies.
      </p>
    </>
  );
}
