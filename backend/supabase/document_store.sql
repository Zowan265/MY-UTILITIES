-- Document store for SmartPay Utilities (Mongo-like adapter).
--
-- Run this in your Supabase Postgres instance:
--   Supabase Dashboard → SQL Editor → paste and run.

CREATE TABLE IF NOT EXISTS public.document_store (
  collection TEXT NOT NULL,
  doc_id TEXT NOT NULL,
  data JSONB NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (collection, doc_id)
);

-- The backend connects as the Postgres role over a direct connection and
-- bypasses RLS. Enable RLS with NO policies so the PostgREST-exposed roles
-- (anon, authenticated) can never read or write this table via the public API.
ALTER TABLE public.document_store ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.document_store FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.document_store FROM anon, authenticated;

-- Basic indexes
CREATE INDEX IF NOT EXISTS idx_document_store_collection_created_at
  ON public.document_store (collection, created_at DESC);

-- Optional: speed up existence checks / common JSON lookups
-- (GIN on jsonb can be expensive, but helps for medium-sized datasets)
CREATE INDEX IF NOT EXISTS idx_document_store_data_gin
  ON public.document_store USING GIN (data);

