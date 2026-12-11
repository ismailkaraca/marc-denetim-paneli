
alter table public.marc_reviews add column review_revision bigint not null default 1 check(review_revision>0), add column expected_revision bigint check(expected_revision is null);
grant update(expected_revision) on public.marc_reviews to authenticated;
-- The BEFORE trigger consumes expected_revision and the stored value remains NULL.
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
 new.review_revision=old.review_revision+1;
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
alter table public.marc_cases alter column blind_review set default true;
create or replace function marc_private.may_see_other_review(p_case uuid) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.marc_members m join public.marc_cases c on c.id=p_case where m.user_id=(select auth.uid()) and m.active and not c.blind_review and (m.role<>'expert' or exists(select 1 from public.marc_reviews r where r.case_id=p_case and r.expert_id=m.user_id and r.submitted_at is not null)))
$$;
revoke all on function marc_private.may_see_other_review(uuid) from public,anon;
grant execute on function marc_private.may_see_other_review(uuid) to authenticated;
alter policy reviews_read on public.marc_reviews using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active) and (expert_id=(select auth.uid()) or (submitted_at is not null and marc_private.may_see_other_review(case_id))));
alter policy corrections_read on public.marc_corrections using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active) and (author_id=(select auth.uid()) or exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail') or marc_private.may_see_other_review(case_id)));
alter policy comments_read on public.marc_comments using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active) and (author_id=(select auth.uid()) or exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail') or marc_private.may_see_other_review(case_id)));
alter policy evidence_read on public.marc_evidence using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active) and (author_id=(select auth.uid()) or exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail') or marc_private.may_see_other_review(case_id)));
alter policy gold_read on public.marc_gold using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active) and (exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail') or marc_private.may_see_other_review(case_id)));
create or replace function marc_private.review_basis(p_case uuid) returns jsonb language sql stable set search_path='' as $$
 select coalesce(jsonb_object_agg(expert_id::text,review_revision),'{}'::jsonb) from public.marc_reviews where case_id=p_case and submitted_at is not null
$$;
revoke all on function marc_private.review_basis(uuid) from public,anon;
grant execute on function marc_private.review_basis(uuid) to authenticated;
create or replace function marc_private.check_gold_review_basis() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='INSERT' or new.decisions is distinct from old.decisions or new.final_fields is distinct from old.final_fields or new.rationale is distinct from old.rationale then
  if new.decisions->'review_basis' is distinct from marc_private.review_basis(new.case_id) then raise exception 'Uzman değerlendirmeleri değişmiş veya onay temeli eksik. Nihai karşılaştırmayı yeniden açın.' using errcode='40001';end if;
 end if;
 return new;
end $$;
create trigger marc_gold_review_basis before insert or update on public.marc_gold for each row execute function marc_private.check_gold_review_basis();
