-- Add actual received cash to sales movements.
-- Existing sales are initialized as fully paid to preserve historical totals.
alter table public.movements
  add column if not exists actual_received bigint not null default 0;

update public.movements
set actual_received = total
where type = 'OUT' and actual_received = 0;

alter table public.movements
  drop constraint if exists movements_actual_received_nonnegative;
alter table public.movements
  add constraint movements_actual_received_nonnegative
  check (actual_received >= 0);
