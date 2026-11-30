-- 0012 — App members are always AGENT (vivek, 2026-11-30).
--
-- The seed promoted every users row with a super admin's email to
-- SUPER_ADMIN, including that person's app member rows (external_ref set,
-- created by POST /members). A service key may write a product user only as
-- AGENT (users_self_update WITH CHECK, 0009), so from then on every
-- POST /members for that person failed with an RLS error and their
-- "Invite friends" page in every app showed "Rewards are taking a short
-- break". The seed now skips member rows; this puts the rows back and makes
-- the rule a constraint so it cannot happen again.
--
-- Safe to run twice.

UPDATE public.users
   SET role = 'AGENT', updated_at = now()
 WHERE external_ref IS NOT NULL
   AND role <> 'AGENT';

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'users_product_user_role_check') THEN
    ALTER TABLE public.users ADD CONSTRAINT users_product_user_role_check
      CHECK (external_ref IS NULL OR role = 'AGENT');
  END IF;
END
$$;
