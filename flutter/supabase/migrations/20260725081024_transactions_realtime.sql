-- Transactions table for SmartPay
DROP TYPE IF EXISTS public.tx_status CASCADE;
CREATE TYPE public.tx_status AS ENUM ('success', 'pending', 'failed', 'queued');

DROP TYPE IF EXISTS public.tx_category CASCADE;
CREATE TYPE public.tx_category AS ENUM ('electricity', 'water', 'tv', 'airtime');

CREATE TABLE IF NOT EXISTS public.transactions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  service TEXT NOT NULL,
  description TEXT NOT NULL,
  account_ref TEXT NOT NULL,
  amount DECIMAL(12, 2) NOT NULL,
  category public.tx_category NOT NULL,
  tx_status public.tx_status DEFAULT 'pending'::public.tx_status,
  tx_ref TEXT UNIQUE,
  token TEXT,
  queued_offline BOOLEAN DEFAULT false,
  created_at TIMESTAMPTZ DEFAULT now(),
  updated_at TIMESTAMPTZ DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_transactions_user_id ON public.transactions(user_id);
CREATE INDEX IF NOT EXISTS idx_transactions_created_at ON public.transactions(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_transactions_category ON public.transactions(category);

-- Enable realtime
ALTER TABLE public.transactions REPLICA IDENTITY FULL;

-- Enable RLS
ALTER TABLE public.transactions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "users_manage_own_transactions" ON public.transactions;
CREATE POLICY "users_manage_own_transactions"
ON public.transactions
FOR ALL
TO authenticated
USING (user_id = auth.uid())
WITH CHECK (user_id = auth.uid());

-- Auto-update updated_at
CREATE OR REPLACE FUNCTION public.handle_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_transactions_updated ON public.transactions;
CREATE TRIGGER on_transactions_updated
  BEFORE UPDATE ON public.transactions
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

-- Seed sample transactions for existing users
DO $$
DECLARE
  existing_user_id UUID;
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = 'auth' AND table_name = 'users'
  ) THEN
    SELECT id INTO existing_user_id FROM auth.users LIMIT 1;
    IF existing_user_id IS NOT NULL THEN
      INSERT INTO public.transactions (user_id, service, description, account_ref, amount, category, tx_status, tx_ref, created_at)
      VALUES
        (existing_user_id, 'ESCOM Token', 'Electricity Token', 'Meter 12345678', 5000.00, 'electricity'::public.tx_category, 'success'::public.tx_status, 'TXN202607250001', now() - interval '2 hours'),
        (existing_user_id, 'LWB Water Bill', 'Water Bill', 'Account 98765', 3500.00, 'water'::public.tx_category, 'success'::public.tx_status, 'TXN202607240001', now() - interval '1 day'),
        (existing_user_id, 'DStv Compact', 'TV Subscription', 'IUC 1234567890', 12500.00, 'tv'::public.tx_category, 'success'::public.tx_status, 'TXN202607220001', now() - interval '3 days'),
        (existing_user_id, 'TNM Airtime', 'Airtime Top-Up', '+265 999 123 456', 2000.00, 'airtime'::public.tx_category, 'success'::public.tx_status, 'TXN202607210001', now() - interval '4 days'),
        (existing_user_id, 'ESCOM Token', 'Electricity Token', 'Meter 12345678', 2000.00, 'electricity'::public.tx_category, 'failed'::public.tx_status, 'TXN202607200001', now() - interval '5 days'),
        (existing_user_id, 'BWB Water Bill', 'Water Bill', 'Account 54321', 2800.00, 'water'::public.tx_category, 'pending'::public.tx_status, 'TXN202607190001', now() - interval '6 days'),
        (existing_user_id, 'Airtel Airtime', 'Airtime Top-Up', '+265 888 456 789', 1000.00, 'airtime'::public.tx_category, 'success'::public.tx_status, 'TXN202607180001', now() - interval '7 days'),
        (existing_user_id, 'GOtv Max', 'TV Subscription', 'IUC 9876543210', 8500.00, 'tv'::public.tx_category, 'success'::public.tx_status, 'TXN202607150001', now() - interval '10 days')
      ON CONFLICT (tx_ref) DO NOTHING;
    END IF;
  END IF;
EXCEPTION
  WHEN OTHERS THEN
    RAISE NOTICE 'Seed data skipped: %', SQLERRM;
END $$;
