-- StockFlow cloud migration: archived products stay hidden from active stock,
-- while their transaction history remains intact.
ALTER TABLE public.products
  ADD COLUMN IF NOT EXISTS is_archived boolean NOT NULL DEFAULT false;

-- Tell PostgREST to reload its schema cache immediately.
NOTIFY pgrst, 'reload schema';
