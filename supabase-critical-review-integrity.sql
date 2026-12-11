
create or replace function marc_private.validate_review_payload() returns trigger language plpgsql set search_path='' as $$
declare originals jsonb; original jsonb; d jsonb; a jsonb; f jsonb; item jsonb; k text; st text; tag text; ids text[]; corrected jsonb;
begin
 select original_fields into originals from public.marc_cases where id=new.case_id;
 if originals is null then raise exception 'Orijinal MARC kaydı bulunamadı';end if;
 if jsonb_typeof(new.field_decisions) is distinct from 'object' or jsonb_typeof(new.proposed_fields) is distinct from 'array' then raise exception 'İnceleme veri yapısı geçersiz';end if;
 if new.submitted_at is not null and new.field_decisions='{}'::jsonb and new.proposed_fields='[]'::jsonb then raise exception 'Boş değerlendirme gönderilemez. En az bir alanı değerlendirin veya yeni alan önerin.';end if;
 ids:=array(select x->>'id' from jsonb_array_elements(originals) x);
 for k,d in select key,value from jsonb_each(new.field_decisions) loop
  select x into original from jsonb_array_elements(originals) x where x->>'id'=k;
  if original is null then raise exception 'Orijinal kayıtta olmayan alan kimliği: %',k;end if;
  st:=d->>'status';tag:=original->>'tag';
  if jsonb_typeof(d) is distinct from 'object' or st is null or st not in ('correct','partial','wrong','extra','unknown','alternative','na','other') then raise exception 'Geçersiz karar: %',tag;end if;
  if new.submitted_at is not null and st<>'correct' and length(btrim(coalesce(d->>'reason','')))=0 then raise exception 'Gerekçe zorunlu: %',tag;end if;
  corrected:=d->'corrected';
  if st in ('partial','wrong','alternative') then
   if jsonb_typeof(corrected) is distinct from 'object' or corrected->>'id' is distinct from k or corrected->>'tag' is distinct from tag then raise exception 'Düzeltilmiş alan kodu/kimliği geçersiz: %',tag;end if;
  elsif st='correct' then
   if corrected is not null and corrected is distinct from original then raise exception 'Değişen alan doğru olarak işaretlenemez: %',tag;end if;
  elsif corrected is not null and corrected<>'null'::jsonb then raise exception 'Bu karar MARC düzeltmesi içeremez: %',tag;
  end if;
 end loop;
 for a in select value from jsonb_array_elements(new.proposed_fields) loop
  f:=a->'field';
  if jsonb_typeof(a) is distinct from 'object' or jsonb_typeof(f) is distinct from 'object' or jsonb_typeof(f->'id') is distinct from 'string' or coalesce(f->>'id','')='' or coalesce(f->>'tag','') !~ '^[0-9]{3}$' or f->>'tag'='000' then raise exception 'Yeni MARC alanı kimliği veya kodu geçersiz';end if;
  if f->>'id'=any(ids) then raise exception 'Yeni alan kimliği benzersiz olmalı';end if;
  ids:=array_append(ids,f->>'id');
  if coalesce(a->>'anchor_field_id','')<>'' and not exists(select 1 from jsonb_array_elements(originals) x where x->>'id'=a->>'anchor_field_id') then raise exception 'İlişkili orijinal alan bulunamadı';end if;
  if new.submitted_at is not null and length(btrim(coalesce(a->>'reason','')))=0 then raise exception 'Yeni MARC alanı için gerekçe zorunlu';end if;
 end loop;
 for f in
  select value->'corrected' from jsonb_each(new.field_decisions) where value->>'status' in ('partial','wrong','alternative')
  union all select value->'field' from jsonb_array_elements(new.proposed_fields)
 loop
  tag:=f->>'tag';
  if tag ~ '^(LDR|00[1-9])$' then
   if jsonb_typeof(f->'value') is distinct from 'string' then raise exception 'Kontrol alanı metin olmalı: %',tag;end if;
   if new.submitted_at is not null and ((tag='LDR' and length(f->>'value')<>24) or (tag='006' and length(f->>'value')<>18) or (tag='008' and length(f->>'value')<>40) or (tag='007' and length(f->>'value')=0) or (tag='005' and f->>'value' !~ '^[0-9]{14}\.[0-9]$')) then raise exception 'Kontrol alanı biçimi geçersiz: %',tag;end if;
  else
   if coalesce(f->>'ind1','') !~ '^[ a-zA-Z0-9]$' or coalesce(f->>'ind2','') !~ '^[ a-zA-Z0-9]$' or jsonb_typeof(f->'subs') is distinct from 'array' then raise exception 'Gösterge veya alt alan yapısı geçersiz: %',tag;end if;
   if jsonb_array_length(f->'subs')=0 then raise exception 'Alt alan gerekli: %',tag;end if;
   for item in select value from jsonb_array_elements(f->'subs') loop
    if jsonb_typeof(item) is distinct from 'object' or coalesce(item->>'code','') !~ '^[a-zA-Z0-9]$' or jsonb_typeof(item->'value') is distinct from 'string' then raise exception 'Alt alan kodu veya değeri geçersiz: %',tag;end if;
   end loop;
  end if;
 end loop;
 return new;
end $$;
revoke all on function marc_private.validate_review_payload() from public,anon,authenticated;
create trigger marc_review_payload_guard before insert or update on public.marc_reviews for each row execute function marc_private.validate_review_payload();

create sequence public.marc_correction_revision_seq as bigint;
alter table public.marc_corrections add column correction_revision bigint not null default 1 check(correction_revision>0);
revoke all on sequence public.marc_correction_revision_seq from public,anon,authenticated;
grant usage on sequence public.marc_correction_revision_seq to authenticated;
create function marc_private.set_correction_revision() returns trigger language plpgsql set search_path='' as $$
begin new.correction_revision=nextval('public.marc_correction_revision_seq'::regclass);return new;end $$;
revoke all on function marc_private.set_correction_revision() from public,anon,authenticated;
create trigger marc_correction_revision before insert or update on public.marc_corrections for each row execute function marc_private.set_correction_revision();
create or replace function marc_private.check_gold_review_basis() returns trigger language plpgsql set search_path='' as $$
declare basis jsonb; proposals jsonb;
begin
 select coalesce(jsonb_object_agg(expert_id::text,review_revision),'{}'::jsonb) into basis from public.marc_reviews where case_id=new.case_id and submitted_at is not null;
 select coalesce(jsonb_object_agg(id::text,correction_revision),'{}'::jsonb) into proposals from public.marc_corrections where case_id=new.case_id;
 if new.decisions->'review_basis' is distinct from basis or new.decisions->'correction_basis' is distinct from proposals then raise exception 'Uzman değerlendirmeleri veya alan önerileri değişmiş. Nihai karşılaştırmayı yeniden açın.' using errcode='40001';end if;
 return new;
end $$;
create or replace function marc_private.may_see_other_review(p_case uuid) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.marc_members m join public.marc_cases c on c.id=p_case where m.user_id=(select auth.uid()) and m.active and not c.blind_review and (m.role<>'expert' or exists(select 1 from public.marc_reviews r where r.case_id=p_case and r.expert_id=m.user_id and r.submitted_at is not null and (r.field_decisions<>'{}'::jsonb or r.proposed_fields<>'[]'::jsonb))))
$$;
