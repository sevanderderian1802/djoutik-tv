create sequence if not exists public.sync_seq;
create table if not exists public.sync_records (
  space text not null,
  id text not null,
  data text not null,
  updated bigint not null,
  seq bigint not null default nextval('public.sync_seq'),
  primary key (space, id)
);
create index if not exists sync_records_seq on public.sync_records (space, seq);
alter table public.sync_records enable row level security;
revoke all on public.sync_records from anon, authenticated;
revoke all on sequence public.sync_seq from anon, authenticated;

create or replace function public.sync_space(secret text) returns text
language plpgsql immutable set search_path = '' as $$
begin
  if secret is null or secret !~ '^[0-9a-f]{64}$' then
    raise exception 'invalid space';
  end if;
  return encode(sha256(convert_to(secret, 'UTF8')), 'hex');
end $$;

create or replace function public.sync_pull(p_space text, p_after bigint)
returns table (id text, data text, updated bigint, seq bigint)
language sql stable security definer set search_path = '' as $$
  select r.id, r.data, r.updated, r.seq
  from public.sync_records r
  where r.space = public.sync_space(p_space) and r.seq > p_after
  order by r.seq limit 500
$$;

create or replace function public.sync_push(p_space text, p_records jsonb)
returns text[]
language plpgsql security definer set search_path = '' as $$
declare
  owner text := public.sync_space(p_space);
  accepted text[];
begin
  if jsonb_typeof(p_records) <> 'array' or jsonb_array_length(p_records) > 500 then
    raise exception 'invalid batch';
  end if;
  if exists (
    select 1 from jsonb_to_recordset(p_records) as x(id text, data text, updated bigint)
    where x.id is null or x.data is null or x.updated is null
      or length(x.id) > 64 or length(x.data) > 16000
  ) then
    raise exception 'invalid record';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(owner, 0));
  with written as (
    insert into public.sync_records as r (space, id, data, updated)
    select owner, x.id, x.data, x.updated
    from jsonb_to_recordset(p_records) as x(id text, data text, updated bigint)
    on conflict (space, id) do update
      set data = excluded.data, updated = excluded.updated,
          seq = nextval('public.sync_seq')
      where excluded.updated > r.updated
    returning r.id
  )
  select coalesce(array_agg(w.id), '{}') into accepted from written w;
  return accepted;
end $$;

create or replace function public.sync_forget(p_space text) returns void
language sql security definer set search_path = '' as $$
  delete from public.sync_records where space = public.sync_space(p_space)
$$;

revoke all on function public.sync_space(text) from public, anon, authenticated;
revoke all on function public.sync_pull(text, bigint) from public;
revoke all on function public.sync_push(text, jsonb) from public;
revoke all on function public.sync_forget(text) from public;
grant execute on function public.sync_pull(text, bigint) to anon, authenticated;
grant execute on function public.sync_push(text, jsonb) to anon, authenticated;
grant execute on function public.sync_forget(text) to anon, authenticated;
notify pgrst, 'reload schema';
