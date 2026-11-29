-- 0011 — A higher reward rate for chosen partners (vivek, 2026-11-29).
--
-- Everyone earns the product's user rate (10%). A partner the owner picks
-- (a teacher, a YouTuber) can be given their own rate, e.g. 20%, which then
-- applies to every payment their friends make in any app. NULL = the default.
-- Set from a product's admin through its SERVER key (scoped to its own
-- members by app.service_member from 0010), or by a SUPER_ADMIN.
--
-- Safe to run twice.

ALTER TABLE public.agents ADD COLUMN IF NOT EXISTS custom_rate_bps smallint;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'agents_custom_rate_check') THEN
    ALTER TABLE public.agents ADD CONSTRAINT agents_custom_rate_check
      CHECK (custom_rate_bps IS NULL OR custom_rate_bps BETWEEN 0 AND 5000);
  END IF;
END
$$;

-- The override for one referrer, for the payment route (which reads agents
-- through app.agent_for_referral and may not see the row itself).
CREATE OR REPLACE FUNCTION app.agent_custom_rate(p_agent_id bigint) RETURNS smallint
  LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
    SELECT custom_rate_bps FROM public.agents WHERE id = p_agent_id;
$$;

-- Set or clear (NULL) a member's own rate. Only for the calling key's own
-- product's USER-tier members. Returns false when the member is not theirs.
CREATE OR REPLACE FUNCTION app.set_member_rate(p_agent_id bigint, p_rate_bps smallint) RETURNS boolean
  LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_agent bigint := app.service_member(p_agent_id);
BEGIN
  IF v_agent IS NULL THEN
    RETURN false;
  END IF;
  UPDATE public.agents SET custom_rate_bps = p_rate_bps, updated_at = now() WHERE id = v_agent;
  RETURN true;
END;
$$;

GRANT EXECUTE ON FUNCTION app.agent_custom_rate(bigint) TO calecute_app;
GRANT EXECUTE ON FUNCTION app.set_member_rate(bigint, smallint) TO calecute_app;
