create table public.kids (
  id          uuid primary key default gen_random_uuid(),
  name        text not null check (char_length(name) between 1 and 30),
  daily_limit int  not null default 2 check (daily_limit between 1 and 10),
  created_at  timestamptz not null default now()
);
alter table public.kids enable row level security;
revoke all on public.kids from anon, authenticated;
grant all on public.kids to service_role;

alter table public.usage add column kid_id uuid references public.kids(id) on delete cascade;
alter table public.usage drop constraint usage_pkey;
create unique index usage_day_kid_idx on public.usage (day, kid_id);

alter table public.drawings add column kid_id uuid references public.kids(id) on delete set null;
alter table public.jobs add column kid_id uuid;

create function public.reserve_drawing_kid(p_day date, p_kid uuid)
returns boolean
language plpgsql
security invoker
set search_path = ''
as $$
declare
  lim int;
begin
  select daily_limit into lim from public.kids where id = p_kid;
  if lim is null then return false; end if;
  insert into public.usage (day, kid_id) values (p_day, p_kid) on conflict (day, kid_id) do nothing;
  update public.usage set used = used + 1
   where day = p_day and kid_id = p_kid and used < lim + bonus;
  return found;
end;
$$;

create function public.refund_drawing_kid(p_day date, p_kid uuid)
returns void
language sql
security invoker
set search_path = ''
as $$
  update public.usage set used = greatest(used - 1, 0) where day = p_day and kid_id = p_kid;
$$;

revoke execute on function public.reserve_drawing_kid(date, uuid), public.refund_drawing_kid(date, uuid) from public, anon, authenticated;
grant  execute on function public.reserve_drawing_kid(date, uuid), public.refund_drawing_kid(date, uuid) to service_role;
