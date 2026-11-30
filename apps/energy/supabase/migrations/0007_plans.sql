-- Three plans for the Recallio Energy Auditor app (vivek, 2026-11-29).
--
-- The ₹1,000-per-paper unlock is replaced by three one-time plans for the
-- whole course (all four papers), valid until the exam:
--   1 Basic    ₹199  every daily card, day quiz
--   2 Standard ₹449  + model tests, revision weeks, mistakes list
--   3 Premium  ₹499  + AI doubt help, cram mode, step-by-step numericals,
--                      past papers with answers, weekly report
-- Upgrades cost the difference (Basic→Standard ₹250, Basic→Premium ₹300,
-- Standard→Premium ₹50). Play products: plan_<tier>, plan_<tier>_off<pct>
-- (coupon), up_<from>_<to> (upgrade). See docs/recallio/PRICING.md.
--
-- Anyone who bought a paper before (or redeemed an opening coupon) has a
-- row in energy_manager.entitlements and gets Premium: they paid at least
-- ₹1,000, more than any plan.

create table energy_manager.plan_grants (
  id bigserial primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  tier smallint not null check (tier between 1 and 3),
  source text not null check (source in ('play', 'coupon', 'admin')),
  ref text,                      -- Play order id or coupon code
  created_at timestamptz not null default now()
);
create index on energy_manager.plan_grants (user_id);
alter table energy_manager.plan_grants enable row level security;

alter table energy_manager.play_purchases add column tier smallint;
alter table energy_manager.play_purchases add column upgrade_from smallint;

-- A learner's plan: the highest grant, Premium for earlier paper buyers.
create or replace function public.em_plan_of(p_user uuid)
returns smallint
language sql stable security definer set search_path = '' as $$
  select greatest(
    coalesce((select max(tier) from energy_manager.plan_grants where user_id = p_user), 0),
    case when exists (select 1 from energy_manager.entitlements where user_id = p_user) then 3 else 0 end
  )::smallint;
$$;

-- The signed-in learner's plan: 0 free, 1 Basic, 2 Standard, 3 Premium.
create or replace function public.em_my_plan()
returns smallint
language sql stable security definer set search_path = '' as $$
  select public.em_plan_of(auth.uid());
$$;

revoke all on function public.em_plan_of(uuid) from public, anon, authenticated;
grant execute on function public.em_plan_of(uuid) to service_role;
revoke all on function public.em_my_plan() from public, anon;
grant execute on function public.em_my_plan() to authenticated;

-- Apply a coupon. A discount code returns {"kind":"discount","pct":N,"code":...}
-- for a new plan at checkout. An opening code (reviewer/admin, no
-- discount_pct) opens Premium: {"kind":"unlock","tier":3,"papers":[...]}.
-- "papers" keeps older app versions working.
create or replace function public.em_apply_coupon(p_code text)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  c energy_manager.coupons;
  k text := upper(btrim(coalesce(p_code, '')));
  papers smallint[];
begin
  if uid is null then raise exception 'Sign in first' using errcode = '28000'; end if;
  if (select count(*) from energy_manager.coupon_failures
       where user_id = uid and at > now() - interval '1 hour') >= 10 then
    raise exception 'Too many tries. Please wait an hour.' using errcode = 'P0001';
  end if;

  select * into c from energy_manager.coupons where code = k;
  if not found or not c.active or (c.expires_at is not null and c.expires_at < now()) then
    insert into energy_manager.coupon_failures (user_id) values (uid);
    raise exception 'That code is not valid.' using errcode = 'P0001';
  end if;

  if c.discount_pct is null then
    papers := public.em_redeem_coupon(k);
    insert into energy_manager.plan_grants (user_id, tier, source, ref) values (uid, 3, 'coupon', k);
    return jsonb_build_object('kind', 'unlock', 'tier', public.em_plan_of(uid), 'papers', to_jsonb(papers));
  end if;

  if c.uses >= c.max_uses
     and not exists (select 1 from energy_manager.coupon_redemptions where code = k and user_id = uid) then
    raise exception 'That code has already been used.' using errcode = 'P0001';
  end if;

  insert into energy_manager.coupon_claims (user_id, code, pct)
  values (uid, k, c.discount_pct)
  on conflict (user_id) do update
    set code = excluded.code, pct = excluded.pct, claimed_at = now(), counted = false;

  return jsonb_build_object('kind', 'discount', 'pct', c.discount_pct, 'code', k);
end;
$$;

-- Service-role only: record a Google-verified plan purchase. p_from > 0 is
-- an upgrade, accepted only from a learner who already has that plan.
-- p_pct > 0 is a coupon price for a new plan, accepted only against a fresh
-- coupon claim of that tier. A token already recorded for this learner
-- (a restore) is accepted as it is. Returns the learner's plan.
create or replace function public.em_record_plan_purchase(
  p_user uuid, p_token text, p_product text, p_tier smallint, p_from smallint,
  p_order text, p_time timestamptz, p_pct smallint)
returns smallint
language plpgsql security definer set search_path = '' as $$
declare
  owner uuid;
  cl energy_manager.coupon_claims;
begin
  if p_tier not between 1 and 3 or p_from not between 0 and 2 or p_from >= p_tier then
    raise exception 'Unknown product' using errcode = 'P0001';
  end if;
  select user_id into owner from energy_manager.play_purchases where purchase_token = p_token;
  if owner is not null and owner <> p_user then
    raise exception 'This purchase belongs to another account' using errcode = 'P0001';
  end if;

  if owner is null and p_from > 0 and public.em_plan_of(p_user) < p_from then
    raise exception 'Upgrade not found for this account. Restore your earlier plan first.' using errcode = 'P0001';
  end if;

  if owner is null and p_pct > 0 then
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

  if owner is null then
    insert into energy_manager.play_purchases
      (purchase_token, user_id, product_id, order_id, purchase_time, discount_pct, coupon, tier, upgrade_from)
    values (p_token, p_user, p_product, p_order, p_time, p_pct, case when p_pct > 0 then cl.code end, p_tier, p_from);
    insert into energy_manager.plan_grants (user_id, tier, source, ref) values (p_user, p_tier, 'play', p_order);
  end if;
  return public.em_plan_of(p_user);
end;
$$;

revoke all on function public.em_record_plan_purchase(uuid, text, text, smallint, smallint, text, timestamptz, smallint)
  from public, anon, authenticated;
grant execute on function public.em_record_plan_purchase(uuid, text, text, smallint, smallint, text, timestamptz, smallint)
  to service_role;

-- AI doubt help (Premium). One row per question, kept for the daily limit
-- and for answers learners report.
create table energy_manager.ai_requests (
  id bigserial primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  card_id text,
  question text not null,
  answer text,
  reported boolean not null default false,
  created_at timestamptz not null default now()
);
create index on energy_manager.ai_requests (user_id, created_at);
alter table energy_manager.ai_requests enable row level security;

-- Service-role only: checks Premium and the daily limit (India date), then
-- records the question. Returns the request id.
create or replace function public.em_ai_begin(p_user uuid, p_card text, p_question text, p_limit integer)
returns bigint
language plpgsql security definer set search_path = '' as $$
declare
  id bigint;
begin
  if public.em_plan_of(p_user) < 3 then
    raise exception 'AI doubt help is part of Premium.' using errcode = 'P0001';
  end if;
  if (select count(*) from energy_manager.ai_requests
       where user_id = p_user
         and (created_at at time zone 'Asia/Kolkata')::date = (now() at time zone 'Asia/Kolkata')::date) >= p_limit then
    raise exception 'You have asked % doubts today. More tomorrow.', p_limit using errcode = 'P0001';
  end if;
  insert into energy_manager.ai_requests (user_id, card_id, question)
  values (p_user, left(p_card, 80), left(p_question, 500))
  returning ai_requests.id into id;
  return id;
end;
$$;

create or replace function public.em_ai_finish(p_id bigint, p_answer text)
returns void
language sql security definer set search_path = '' as $$
  update energy_manager.ai_requests set answer = p_answer where id = p_id;
$$;

create or replace function public.em_ai_report(p_user uuid, p_id bigint)
returns void
language sql security definer set search_path = '' as $$
  update energy_manager.ai_requests set reported = true where id = p_id and user_id = p_user;
$$;

revoke all on function public.em_ai_begin(uuid, text, text, integer) from public, anon, authenticated;
revoke all on function public.em_ai_finish(bigint, text) from public, anon, authenticated;
revoke all on function public.em_ai_report(uuid, bigint) from public, anon, authenticated;
grant execute on function public.em_ai_begin(uuid, text, text, integer) to service_role;
grant execute on function public.em_ai_finish(bigint, text) to service_role;
grant execute on function public.em_ai_report(uuid, bigint) to service_role;

-- Deleting your data now also deletes your AI doubts. Purchases and plan
-- grants stay, so nothing paid for is lost.
create or replace function public.em_delete_my_data() returns void
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then raise exception 'Sign in first' using errcode = '28000'; end if;
  delete from energy_manager.study_log where user_id = uid;
  delete from energy_manager.fsrs_state where user_id = uid;
  delete from energy_manager.learners where user_id = uid;
  delete from energy_manager.review_log where user_id = uid;
  delete from energy_manager.card_state where user_id = uid;
  delete from energy_manager.enrolments where user_id = uid;
  delete from energy_manager.profiles where user_id = uid;
  delete from energy_manager.ai_requests where user_id = uid;
end $$;
revoke all on function public.em_delete_my_data() from public, anon;
grant execute on function public.em_delete_my_data() to authenticated;
