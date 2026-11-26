-- StockFlow public shared workspace: no sign-in, one cloud dataset for every APK install.
-- Run once in Supabase SQL Editor. Anyone with the public app can read and modify all business data.
begin;

alter table public.organizations alter column owner_id drop not null;
alter table public.products alter column user_id drop not null;
alter table public.movements alter column user_id drop not null;
alter table public.expenses alter column user_id drop not null;

insert into public.organizations (id, name, owner_id)
values ('00000000-0000-4000-8000-000000000001', 'StockFlow Bersama', null)
on conflict (id) do update set name = excluded.name;

update public.products
set organization_id = '00000000-0000-4000-8000-000000000001';
update public.movements
set organization_id = '00000000-0000-4000-8000-000000000001';
update public.expenses
set organization_id = '00000000-0000-4000-8000-000000000001';

-- Remove prior authenticated-user / business-member policies on the shared data tables.
do $$
declare p record;
begin
  for p in
    select policyname, tablename
    from pg_policies
    where schemaname = 'public'
      and tablename in ('products', 'movements', 'expenses')
  loop
    execute format('drop policy if exists %I on public.%I', p.policyname, p.tablename);
  end loop;
end $$;

create policy "public shared access products" on public.products
for all to anon, authenticated using (true) with check (true);
create policy "public shared access movements" on public.movements
for all to anon, authenticated using (true) with check (true);
create policy "public shared access expenses" on public.expenses
for all to anon, authenticated using (true) with check (true);

grant select, insert, update, delete on public.products to anon, authenticated;
grant select, insert, update, delete on public.movements to anon, authenticated;
grant select, insert, update, delete on public.expenses to anon, authenticated;
grant usage, select on all sequences in schema public to anon, authenticated;

commit;
