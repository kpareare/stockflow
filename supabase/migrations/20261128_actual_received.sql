-- Add actual received cash to sales movements.
-- Backfill old records once while the new column is still nullable.
alter table public.movements
  add column if not exists actual_received bigint;

update public.movements
set actual_received = total
where actual_received is null;

alter table public.movements
  alter column actual_received set default 0,
  alter column actual_received set not null;

alter table public.movements
  drop constraint if exists movements_actual_received_nonnegative;
alter table public.movements
  add constraint movements_actual_received_nonnegative
  check (actual_received >= 0);
