-- One price for the Recallio Energy Auditor app (vivek, 2026-12-20).
--
-- ₹999, paid once, opens everything in all four papers with no end date, so
-- a learner can move the exam date and keep studying. It replaces the ₹1,000
-- per-paper unlock. (Basic / Standard / Premium plans were drafted under this
-- number and never run.) Play products: full_course, full_course_off<pct>
-- (coupon). See docs/recallio/PRICING.md.
--
-- The course is kept as ownership of all four papers in
-- energy_manager.entitlements, so earlier app versions open it too. Anyone
-- who bought a paper before (or redeemed an opening coupon) has the full
-- course: they paid at least ₹1,000.

create or replace function public.em_has_course(p_user uuid)
returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from energy_manager.entitlements where user_id = p_user);
$$;

-- Whether the signed-in learner has the full course.
create or replace function public.em_my_course()
returns boolean
language sql stable security definer set search_path = '' as $$
  select public.em_has_course(auth.uid());
$$;

revoke all on function public.em_has_course(uuid) from public, anon, authenticated;
grant execute on function public.em_has_course(uuid) to service_role;
revoke all on function public.em_my_course() from public, anon;
grant execute on function public.em_my_course() to authenticated;

-- Service-role only: record a Google-verified course purchase and open all
-- four papers. The account, coupon and restore checks are those of
-- em_record_play_purchase (0006), which records the token once.
create or replace function public.em_record_course_purchase(
  p_user uuid, p_token text, p_product text, p_order text, p_time timestamptz, p_pct smallint)
returns smallint[]
language plpgsql security definer set search_path = '' as $$
begin
  perform public.em_record_play_purchase(p_user, p_token, p_product, 1::smallint, p_order, p_time, p_pct);
  insert into energy_manager.entitlements (user_id, section, source, ref)
  select p_user, s, 'play', p_order from generate_series(1, 4) s
  on conflict (user_id, section) do nothing;
  return (select array_agg(section order by section) from energy_manager.entitlements where user_id = p_user);
end;
$$;

revoke all on function public.em_record_course_purchase(uuid, text, text, text, timestamptz, smallint)
  from public, anon, authenticated;
grant execute on function public.em_record_course_purchase(uuid, text, text, text, timestamptz, smallint)
  to service_role;

-- AI doubt help (full course). One row per question, kept for the daily limit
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

-- Service-role only: checks the course and the daily limit (India date), then
-- records the question. Returns the request id.
create or replace function public.em_ai_begin(p_user uuid, p_card text, p_question text, p_limit integer)
returns bigint
language plpgsql security definer set search_path = '' as $$
declare
  id bigint;
begin
  if not public.em_has_course(p_user) then
    raise exception 'AI doubt help is part of the full course.' using errcode = 'P0001';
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

-- Deleting your data now also deletes your AI doubts. Purchases stay,
-- so nothing paid for is lost.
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
