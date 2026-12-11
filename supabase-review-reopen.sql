
create table public.marc_review_versions(
 id uuid primary key default gen_random_uuid(),
 case_id uuid not null,
 expert_id uuid not null,
 submitted_at timestamptz not null,
 archived_at timestamptz not null default now(),
 field_decisions jsonb not null,
 proposed_fields jsonb not null,
 admin_edited_by uuid,
 admin_edited_at timestamptz,
 foreign key(case_id,expert_id) references public.marc_reviews(case_id,expert_id) on delete cascade
);
create index marc_review_versions_lookup on public.marc_review_versions(case_id,expert_id,archived_at desc);
alter table public.marc_review_versions enable row level security;
revoke all on public.marc_review_versions from public,anon,authenticated;
grant select on public.marc_review_versions to authenticated;
create policy review_versions_read on public.marc_review_versions for select to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and (m.user_id=marc_review_versions.expert_id or (m.role='admin' and m.username='ismail'))));
alter policy reviews_update on public.marc_reviews using(expert_id=(select auth.uid()) and exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='expert'));
CREATE OR REPLACE FUNCTION marc_private.check_review_submission()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare f jsonb; d jsonb; a jsonb; c jsonb; st text; owner_edit boolean;
begin
 owner_edit:=(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
 if old.submitted_at is not null and not owner_edit then
  if old.expert_id is distinct from auth.uid() or new.submitted_at is not null or new.field_decisions is distinct from old.field_decisions or new.proposed_fields is distinct from old.proposed_fields or not exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='expert') then
   raise exception 'Önce kendi gönderilmiş değerlendirmenizi yeniden düzenlemeye açın';
  end if;
 end if;
 if owner_edit then new.admin_edited_by=auth.uid();new.admin_edited_at=now();new.submitted_at=old.submitted_at;end if;
 new.updated_at=now();
 if new.submitted_at is null and not owner_edit then return new;end if;
 for f in select jsonb_array_elements(original_fields) from public.marc_cases where id=new.case_id loop
  d=new.field_decisions->(f->>'id'); st=d->>'status';
  if d is null then continue;end if;
  if st is null or st not in ('correct','partial','wrong','extra','unknown','alternative','na','other') then raise exception 'Geçersiz değerlendirme durumu: %',f->>'tag';end if;
  if st<>'correct' and length(btrim(coalesce(d->>'reason','')))=0 then raise exception 'Gerekçe zorunlu: %',f->>'tag';end if;
  if st in ('partial','wrong','alternative') then
   c=d->'corrected';
   if c is null or c->>'tag' is distinct from f->>'tag' or c->>'id' is distinct from f->>'id' or (coalesce(c->>'value','')='' and coalesce(jsonb_array_length(c->'subs'),0)=0) then raise exception 'Düzeltilmiş alan gerekli: %',f->>'tag';end if;
  end if;
 end loop;
 for a in select jsonb_array_elements(new.proposed_fields) loop
  if length(btrim(coalesce(a->>'reason','')))=0 or coalesce(a->'field'->>'tag','') !~ '^[0-9]{3}$' then raise exception 'Eksik alan önerisinin kodu ve gerekçesi gerekli';end if;
 end loop;
 if not owner_edit then new.submitted_at=now();end if;return new;
end $function$
;
create function marc_private.archive_reopened_review() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if old.submitted_at is not null and new.submitted_at is null then
  insert into public.marc_review_versions(case_id,expert_id,submitted_at,field_decisions,proposed_fields,admin_edited_by,admin_edited_at)
  values(old.case_id,old.expert_id,old.submitted_at,old.field_decisions,old.proposed_fields,old.admin_edited_by,old.admin_edited_at);
 end if;
 return new;
end $$;
revoke all on function marc_private.archive_reopened_review() from public,anon,authenticated;
create trigger marc_archive_reopened_review after update on public.marc_reviews for each row execute function marc_private.archive_reopened_review();
