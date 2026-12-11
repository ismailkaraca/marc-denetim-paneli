
alter table public.marc_corrections add column if not exists other_decision text;
alter table public.marc_corrections drop constraint marc_corrections_status_check;
alter table public.marc_corrections add constraint marc_corrections_status_check check(status in ('correct','partial','wrong','missing','extra','unknown','alternative','na','other'));
alter table public.marc_corrections add constraint marc_corrections_other_decision_check check(status<>'other' or length(btrim(coalesce(other_decision,''))) between 1 and 2000);
grant insert(other_decision),update(other_decision) on public.marc_corrections to authenticated;
CREATE OR REPLACE FUNCTION marc_private.check_review_submission()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare f jsonb; d jsonb; a jsonb; c jsonb; st text; owner_edit boolean;
begin
 owner_edit:=(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
 if old.submitted_at is not null and not owner_edit then raise exception 'Gönderilen değerlendirme değiştirilemez';end if;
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
create or replace function marc_private.review_other_category() returns trigger language plpgsql security invoker set search_path='' as $$
begin
 if exists(select 1 from jsonb_each(new.field_decisions) d where d.value->>'category'='Diğer' and length(btrim(coalesce(d.value->>'other_category','')))=0) then raise exception 'Diğer hata kategorisinin adı zorunlu';end if;
 if exists(select 1 from jsonb_each(new.field_decisions) d where d.value->>'status'='other' and (jsonb_typeof(d.value->'other_decision') is distinct from 'string' or length(btrim(coalesce(d.value->>'other_decision',''))) not between 1 and 2000)) then raise exception 'Diğer kararın açıklaması zorunludur';end if;
 return new;
end $$;
revoke all on function marc_private.review_other_category() from public,anon,authenticated;
