-- Run after multi_user_migration.sql.
-- Exposes usernames in the member roster; passwords are never stored in public tables.
drop function if exists public.list_business_members();
create function public.list_business_members()
returns table(user_id uuid, username text, role text, joined_at timestamptz)
language sql stable security definer set search_path = public, auth
as $$
  select m.user_id,
    coalesce(u.raw_user_meta_data->>'username', split_part(u.email, '@', 1)) as username,
    m.role, m.joined_at
  from public.organization_members m
  join auth.users u on u.id = m.user_id
  where m.organization_id = (
    select mine.organization_id from public.organization_members mine
    where mine.user_id = auth.uid()
    order by (mine.role = 'owner') desc limit 1
  )
  and exists (
    select 1 from public.organization_members mine
    where mine.organization_id = m.organization_id and mine.user_id = auth.uid()
  )
  order by case m.role when 'owner' then 0 when 'admin' then 1 else 2 end, m.joined_at;
$$;
grant execute on function public.list_business_members() to authenticated;
