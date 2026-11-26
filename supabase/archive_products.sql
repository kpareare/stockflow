-- StockFlow: archive products without deleting linked movement history.
alter table public.products
add column if not exists is_archived boolean not null default false;
