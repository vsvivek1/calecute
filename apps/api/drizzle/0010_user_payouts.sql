-- 0010 — USER-tier rewards are 10% and paid out monthly (vivek, 2026-11-29).
--
--   1. Every app user earns 10% of the net of each payment an invited friend
--      makes, for life: products.user_rate_bps default and existing rows move
--      from 100 (1%) to 1000 (10%). A product someone set by hand to another
--      value is left alone.
--   2. A member gives PAN and UPI inside the app they use. The app's SERVER
--      key reaches payout_profiles only through the two SECURITY DEFINER
--      helpers below, which are scoped to that product's own USER-tier
--      members and never return a PAN.
--   3. A refunded payment cancels its unpaid commission, through a helper
--      scoped to the key's own product.
--
-- Safe to run twice.

ALTER TABLE public.products ALTER COLUMN user_rate_bps SET DEFAULT 1000;
UPDATE public.products SET user_rate_bps = 1000 WHERE user_rate_bps = 100;

-- The USER-tier member behind p_agent_id, if it belongs to the calling key's
-- product. Null otherwise, which every helper below treats as "not found".
CREATE OR REPLACE FUNCTION app.service_member(p_agent_id bigint) RETURNS bigint
  LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
    SELECT a.id FROM public.agents a
     WHERE a.id = p_agent_id
       AND a.tier = 'USER'
       AND app.is_service()
       AND a.source_product_id = app.current_product_id();
$$;

-- What we hold for a member, masked. Never the PAN itself.
CREATE OR REPLACE FUNCTION app.member_payout_profile(p_agent_id bigint)
  RETURNS TABLE (pan_status text, pan_last4 text, upi_id text, updated_at timestamptz)
  LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
    SELECT pp.pan_status::text, pp.pan_last4, pp.upi_id, pp.updated_at
      FROM public.payout_profiles pp
     WHERE pp.agent_id = app.service_member(p_agent_id);
$$;

-- Save a member's PAN (already encrypted and fingerprinted by the API) and/or
-- UPI id. A PAN registered to another account raises PAN_ALREADY_USED. A new
-- or changed PAN goes back to PENDING_VERIFICATION; the same PAN again keeps
-- its status. Returns false when the member is not this product's.
CREATE OR REPLACE FUNCTION app.save_member_payout_profile(
  p_agent_id bigint,
  p_pan_ciphertext text,
  p_pan_fingerprint text,
  p_pan_last4 text,
  p_upi_id text
) RETURNS boolean
  LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_agent bigint := app.service_member(p_agent_id);
BEGIN
  IF v_agent IS NULL THEN
    RETURN false;
  END IF;

  IF p_pan_fingerprint IS NOT NULL AND EXISTS (
    SELECT 1 FROM public.payout_profiles
     WHERE pan_fingerprint = p_pan_fingerprint AND agent_id <> v_agent
  ) THEN
    RAISE EXCEPTION 'PAN_ALREADY_USED' USING ERRCODE = 'P0001';
  END IF;

  INSERT INTO public.payout_profiles AS pp
    (agent_id, pan_ciphertext, pan_fingerprint, pan_last4, pan_status, upi_id, updated_at)
  VALUES (
    v_agent, p_pan_ciphertext, p_pan_fingerprint, p_pan_last4,
    CASE WHEN p_pan_fingerprint IS NULL THEN 'NOT_SUBMITTED' ELSE 'PENDING_VERIFICATION' END::pan_status,
    p_upi_id, now()
  )
  ON CONFLICT (agent_id) DO UPDATE SET
    pan_ciphertext  = COALESCE(EXCLUDED.pan_ciphertext, pp.pan_ciphertext),
    pan_fingerprint = COALESCE(EXCLUDED.pan_fingerprint, pp.pan_fingerprint),
    pan_last4       = COALESCE(EXCLUDED.pan_last4, pp.pan_last4),
    pan_status      = CASE
                        WHEN EXCLUDED.pan_fingerprint IS NULL
                          OR EXCLUDED.pan_fingerprint IS NOT DISTINCT FROM pp.pan_fingerprint
                        THEN pp.pan_status
                        ELSE 'PENDING_VERIFICATION'::pan_status
                      END,
    pan_verified_at = CASE
                        WHEN EXCLUDED.pan_fingerprint IS NULL
                          OR EXCLUDED.pan_fingerprint IS NOT DISTINCT FROM pp.pan_fingerprint
                        THEN pp.pan_verified_at
                        ELSE NULL
                      END,
    upi_id          = COALESCE(EXCLUDED.upi_id, pp.upi_id),
    updated_at      = now();
  RETURN true;
END;
$$;

-- A refund: cancel the commission on this product's payment unless it has
-- already been paid out. Returns how many rows were cancelled.
CREATE OR REPLACE FUNCTION app.cancel_payment_commission(p_external_ref text) RETURNS integer
  LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  n integer;
BEGIN
  IF NOT app.is_service() THEN
    RETURN 0;
  END IF;
  UPDATE public.commissions c
     SET status = 'CANCELLED', payout_batch_id = NULL
    FROM public.payments p
   WHERE p.id = c.payment_id
     AND p.external_ref = p_external_ref
     AND p.product_id = app.current_product_id()
     AND c.status IN ('ACCRUED', 'APPROVED');
  GET DIAGNOSTICS n = ROW_COUNT;
  RETURN n;
END;
$$;

GRANT EXECUTE ON FUNCTION app.service_member(bigint) TO calecute_app;
GRANT EXECUTE ON FUNCTION app.member_payout_profile(bigint) TO calecute_app;
GRANT EXECUTE ON FUNCTION app.save_member_payout_profile(bigint, text, text, text, text) TO calecute_app;
GRANT EXECUTE ON FUNCTION app.cancel_payment_commission(text) TO calecute_app;
