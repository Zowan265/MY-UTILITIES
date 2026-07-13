-- Database-level amount guardrails for document_store (defense in depth).
-- Run in Supabase SQL Editor after document_store.sql.
--
-- The application layer remains authoritative for provider-specific limits;
-- this trigger blocks obviously invalid amounts even if a buggy client bypasses the API.

CREATE OR REPLACE FUNCTION public.validate_document_store_amount()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  amt NUMERIC;
  prov_code TEXT;
  prov_min NUMERIC;
  prov_max NUMERIC;
BEGIN
  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;

  IF NEW.collection NOT IN (
    'transactions',
    'wallet_topups',
    'wallet_transactions',
    'scheduled_payments'
  ) THEN
    RETURN NEW;
  END IF;

  amt := NULLIF(NEW.data->>'amount', '')::NUMERIC;

  IF amt IS NULL OR amt <= 0 THEN
    RAISE EXCEPTION 'document_store: amount must be a positive number (collection=%)', NEW.collection;
  END IF;

  IF amt > 10000000 THEN
    RAISE EXCEPTION 'document_store: amount % exceeds platform maximum 10000000', amt;
  END IF;

  -- Wallet-only collections: global floor
  IF NEW.collection IN ('wallet_topups', 'wallet_transactions') AND amt < 100 THEN
    RAISE EXCEPTION 'document_store: wallet amount % below minimum 100', amt;
  END IF;

  -- Provider-scoped collections: look up provider bounds when available
  IF NEW.collection IN ('transactions', 'scheduled_payments') THEN
    prov_code := NEW.data->>'provider_code';
    IF prov_code IS NOT NULL AND prov_code <> '' THEN
      SELECT
        NULLIF(d.data->>'min_amount', '')::NUMERIC,
        NULLIF(d.data->>'max_amount', '')::NUMERIC
      INTO prov_min, prov_max
      FROM public.document_store d
      WHERE d.collection = 'providers'
        AND d.data->>'code' = prov_code
      LIMIT 1;

      IF prov_min IS NOT NULL AND amt < prov_min THEN
        RAISE EXCEPTION 'document_store: amount % below provider % minimum %', amt, prov_code, prov_min;
      END IF;

      IF prov_max IS NOT NULL AND amt > prov_max THEN
        RAISE EXCEPTION 'document_store: amount % above provider % maximum %', amt, prov_code, prov_max;
      END IF;
    ELSIF NEW.collection = 'scheduled_payments' AND amt < 100 THEN
      RAISE EXCEPTION 'document_store: scheduled amount % below minimum 100', amt;
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_document_store_amount ON public.document_store;

CREATE TRIGGER trg_validate_document_store_amount
  BEFORE INSERT OR UPDATE ON public.document_store
  FOR EACH ROW
  EXECUTE FUNCTION public.validate_document_store_amount();
