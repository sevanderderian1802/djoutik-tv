create or replace function public.sync_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  used record;
begin
  perform pg_advisory_xact_lock(hashtextextended('djoutik sync limits', 0));
  if (select count(distinct r.space) from public.sync_records r) > 10 then
    raise exception 'too many accounts';
  end if;
  for used in
    select r.space, count(*) as records, sum(length(r.data)) as size
    from public.sync_records r
    where r.space in (select distinct w.space from written w)
    group by r.space
  loop
    if used.records > 20000 or used.size > 30000000 then
      raise exception 'account full';
    end if;
  end loop;
  return null;
end $$;
revoke all on function public.sync_guard() from public, anon, authenticated;

drop trigger if exists sync_guard_insert on public.sync_records;
create trigger sync_guard_insert after insert on public.sync_records
  referencing new table as written
  for each statement execute function public.sync_guard();
drop trigger if exists sync_guard_update on public.sync_records;
create trigger sync_guard_update after update on public.sync_records
  referencing new table as written
  for each statement execute function public.sync_guard();
