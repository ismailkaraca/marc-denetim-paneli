
create sequence public.marc_review_revision_seq as bigint;
select setval('public.marc_review_revision_seq',coalesce((select max(review_revision) from public.marc_reviews),1),true);
revoke all on sequence public.marc_review_revision_seq from public,anon,authenticated;
grant usage on sequence public.marc_review_revision_seq to authenticated;
create function marc_private.set_initial_review_revision() returns trigger language plpgsql set search_path='' as $$
begin new.review_revision=nextval('public.marc_review_revision_seq'::regclass);new.expected_revision=null;return new;end $$;
create trigger marc_initial_review_revision before insert on public.marc_reviews for each row execute function marc_private.set_initial_review_revision();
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
 if new.expected_revision is distinct from old.review_revision then raise exception 'SÜRÜM ÇAKIŞMASI: Bu değerlendirme başka bir sekmede veya cihazda değiştirilmiş. Güncel kaydı açmadan üzerine yazılamaz.' using errcode='40001';end if;
 new.review_revision=nextval('public.marc_review_revision_seq'::regclass);
 new.expected_revision=null;
 new.updated_at=clock_timestamp();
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
