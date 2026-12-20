-- Monthly plans for the Recallio Energy Auditor app (vivek, 2026-12-20).
--
-- The one-time plans of 0007 become Google Play subscriptions, paid every
-- month: Basic ₹199, Standard ₹449, Premium ₹499. A plan is open while its
-- subscription is paid and closes when payment stops. The one-time plan
-- products of 0007 were never on sale with this server, so nothing is
-- carried over. Paper buyers (entitlements) and opening coupons
-- (plan_grants) keep Premium with no end date.
-- See docs/recallio/PRICING.md.

-- The last state Google reported for each subscription.
create table energy_manager.play_subscriptions (
  purchase_token text primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  product_id text not null,
  tier smallint not null check (tier between 1 and 3),
  order_id text,
  offer_pct smallint not null default 0,
  coupon text,
  state text not null,           -- Google's SUBSCRIPTION_STATE_*, without the prefix
  auto_renew boolean not null,
  started_at timestamptz,
  expires_at timestamptz not null,
  replaced boolean not null default false,  -- an upgrade took over
  checked_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);
create index on energy_manager.play_subscriptions (user_id);
alter table energy_manager.play_subscriptions enable row level security;

-- Subscriptions open right now. A renewing one stays open one more day past
-- its date, to cover the time until the renewal is read from Google.
create or replace function energy_manager.open_subscription(p_user uuid)
returns setof energy_manager.play_subscriptions
language sql stable security definer set search_path = '' as $$
  select * from energy_manager.play_subscriptions s
   where s.user_id = p_user
     and not s.replaced
     and s.state in ('ACTIVE', 'IN_GRACE_PERIOD', 'CANCELED')
     and s.expires_at + case when s.auto_renew then interval '1 day' else interval '0' end > now()
   order by s.tier desc, s.expires_at desc
   limit 1;
$$;
revoke all on function energy_manager.open_subscription(uuid) from public, anon, authenticated;

-- The plan that does not end: opening coupons and earlier paper buyers.
create or replace function energy_manager.lasting_plan(p_user uuid)
returns smallint
language sql stable security definer set search_path = '' as $$
  select greatest(
    coalesce((select max(tier) from energy_manager.plan_grants where user_id = p_user), 0),
    case when exists (select 1 from energy_manager.entitlements where user_id = p_user) then 3 else 0 end
  )::smallint;
$$;
revoke all on function energy_manager.lasting_plan(uuid) from public, anon, authenticated;

create or replace function public.em_plan_of(p_user uuid)
returns smallint
language sql stable security definer set search_path = '' as $$
  select greatest(
    energy_manager.lasting_plan(p_user),
    coalesce((select tier from energy_manager.open_subscription(p_user)), 0)
  )::smallint;
$$;

-- The plan with its dates:
--   tier       what is open now (0 free .. 3 Premium)
--   lasting    the part of it that does not end
--   until      paid up to (null without a subscription)
--   renews     false once cancelled in Google Play
--   product    the subscription's Play product
--   check      the server should ask Google again (em-play-verify {refresh})
create or replace function public.em_plan_info(p_user uuid)
returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'tier', public.em_plan_of(p_user),
    'lasting', energy_manager.lasting_plan(p_user),
    'until', s.expires_at,
    'renews', coalesce(s.auto_renew, false),
    'product', s.product_id,
    'check', exists (
      select 1 from energy_manager.play_subscriptions x
       where x.user_id = p_user and not x.replaced and x.state <> 'EXPIRED'
         -- Google forgets a subscription 60 days after it ends.
         and x.expires_at > now() - interval '60 days'
         and (x.expires_at < now() or x.checked_at < now() - interval '1 day')))
  from (select 1) one left join energy_manager.open_subscription(p_user) s on true;
$$;

create or replace function public.em_my_plan_info()
returns jsonb
language sql stable security definer set search_path = '' as $$
  select public.em_plan_info(auth.uid());
$$;

revoke all on function public.em_plan_of(uuid) from public, anon, authenticated;
revoke all on function public.em_plan_info(uuid) from public, anon, authenticated;
grant execute on function public.em_plan_of(uuid) to service_role;
grant execute on function public.em_plan_info(uuid) to service_role;
revoke all on function public.em_my_plan_info() from public, anon;
grant execute on function public.em_my_plan_info() to authenticated;

-- Service-role only: whose subscription a token is, or null.
create or replace function public.em_sub_token_owner(p_token text)
returns uuid
language sql stable security definer set search_path = '' as $$
  select user_id from energy_manager.play_subscriptions where purchase_token = p_token;
$$;

-- Service-role only: a learner's subscriptions worth asking Google about.
create or replace function public.em_sub_tokens(p_user uuid)
returns setof text
language sql stable security definer set search_path = '' as $$
  select purchase_token from energy_manager.play_subscriptions
   where user_id = p_user and not replaced and state <> 'EXPIRED'
     and expires_at > now() - interval '60 days'
   order by expires_at desc limit 5;
$$;

-- Service-role only: save what Google says about a subscription. p_pct > 0
-- is a coupon offer, accepted for a new token only against a coupon claim of
-- that % made in the last 24 hours. p_linked is the subscription this one
-- replaced (an upgrade). Returns true when p_order is a payment not seen
-- before (the first month or a renewal).
create or replace function public.em_record_subscription(
  p_user uuid, p_token text, p_product text, p_tier smallint, p_order text,
  p_state text, p_renew boolean, p_start timestamptz, p_expires timestamptz,
  p_pct smallint, p_linked text)
returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  old energy_manager.play_subscriptions;
  cl energy_manager.coupon_claims;
begin
  -- One writer per token at a time.
  perform pg_advisory_xact_lock(hashtextextended(p_token, 0));
  select * into old from energy_manager.play_subscriptions where purchase_token = p_token;
  if old.user_id is not null and old.user_id <> p_user then
    raise exception 'This purchase belongs to another account' using errcode = 'P0001';
  end if;

  if old.user_id is null and p_pct > 0 then
    select * into cl from energy_manager.coupon_claims where user_id = p_user for update;
    if not found or cl.pct <> p_pct or cl.claimed_at < now() - interval '24 hours' then
      raise exception 'Discount not found for this account. Apply the coupon again.' using errcode = 'P0001';
    end if;
    if not cl.counted then
      update energy_manager.coupons set uses = uses + 1 where code = cl.code;
      insert into energy_manager.coupon_redemptions (code, user_id) values (cl.code, p_user)
      on conflict do nothing;
      update energy_manager.coupon_claims set counted = true where user_id = p_user;
    end if;
  end if;

  insert into energy_manager.play_subscriptions
    (purchase_token, user_id, product_id, tier, order_id, offer_pct, coupon, state, auto_renew, started_at, expires_at)
  values (p_token, p_user, p_product, p_tier, p_order, p_pct, case when p_pct > 0 then cl.code end,
          p_state, p_renew, p_start, p_expires)
  on conflict (purchase_token) do update
    set product_id = excluded.product_id, tier = excluded.tier, order_id = excluded.order_id,
        state = excluded.state, auto_renew = excluded.auto_renew,
        expires_at = excluded.expires_at, checked_at = now();

  if p_linked is not null then
    update energy_manager.play_subscriptions set replaced = true
     where purchase_token = p_linked and user_id = p_user;
  end if;
  return p_order is not null and p_order is distinct from old.order_id;
end;
$$;

revoke all on function public.em_sub_token_owner(text) from public, anon, authenticated;
revoke all on function public.em_sub_tokens(uuid) from public, anon, authenticated;
revoke all on function public.em_record_subscription(uuid, text, text, smallint, text, text, boolean, timestamptz, timestamptz, smallint, text)
  from public, anon, authenticated;
grant execute on function public.em_sub_token_owner(text) to service_role;
grant execute on function public.em_sub_tokens(uuid) to service_role;
grant execute on function public.em_record_subscription(uuid, text, text, smallint, text, text, boolean, timestamptz, timestamptz, smallint, text)
  to service_role;

-- One-time plan purchases are no longer accepted.
drop function public.em_record_plan_purchase(uuid, text, text, smallint, smallint, text, timestamptz, smallint);
