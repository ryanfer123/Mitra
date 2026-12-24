create table public.examples (
  id smallint primary key,
  title text not null check (char_length(title) between 1 and 70),
  prompt text not null check (char_length(prompt) between 1 and 500),
  published boolean not null default false
);
alter table public.examples enable row level security;
revoke all on public.examples from anon, authenticated;
grant select on public.examples to anon, authenticated;
create policy published_examples on public.examples for select to anon, authenticated using (published);
insert into public.examples values
 (1,'Earth and Moon','Show the Moon orbiting Earth in 3D',true),
 (2,'Water in Hindi','Draw a 3D water molecule in Hindi',true),
 (3,'Inside an electric motor','Draw a 3D electric motor',true),
 (4,'Monthly sales','Chart sales: Jan 32, Feb 48, Mar 41, Apr 67',true),
 (5,'Compare two options','Compare trains and flights for a weekend trip.',true),
 (6,'Explain in Tamil','Explain how a rainbow forms in Tamil.',true);

create table public.preferences (
  user_id uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  model text not null check (model ~ '^[a-z0-9._-]{1,80}$'),
  voice text not null check (voice ~ '^[a-z0-9._-]{1,80}$')
);
alter table public.preferences enable row level security;
revoke all on public.preferences from anon, authenticated;
grant select,insert,update,delete on public.preferences to authenticated;
create policy own_preferences on public.preferences for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

-- Only the project administrator can add an approved user or change their daily allowance.
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
grant usage on schema private to authenticated;
create table private.hosted_members (
  user_id uuid primary key references auth.users(id) on delete cascade,
  daily_limit smallint not null default 10 check (daily_limit between 0 and 100),
  usage_date date,
  used integer not null default 0
);
alter table private.hosted_members enable row level security;
revoke all on private.hosted_members from public, anon, authenticated;
create function private.reserve_answer() returns text
language plpgsql security definer set search_path = '' as $$
declare
  caller uuid := auth.uid();
  today date := timezone('UTC',now())::date;
begin
  if caller is null then return 'denied'; end if;
  update private.hosted_members
  set used = case when usage_date = today then used+1 else 1 end, usage_date = today
  where user_id = caller and daily_limit > 0 and (usage_date is distinct from today or used < daily_limit);
  if found then return 'allowed'; end if;
  if exists (select 1 from private.hosted_members where user_id = caller and daily_limit > 0)
    then return 'limit'; end if;
  return 'denied';
end;
$$;
create function public.reserve_answer() returns text
language sql security invoker set search_path = '' as $$ select private.reserve_answer(); $$;
revoke execute on function private.reserve_answer(), public.reserve_answer() from public,anon;
grant execute on function private.reserve_answer(), public.reserve_answer() to authenticated;
