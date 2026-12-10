CREATE OR REPLACE FUNCTION marc_private.check_review_submission()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare f jsonb; d jsonb; a jsonb; c jsonb; st text;
begin
 if old.submitted_at is not null then raise exception 'Gönderilen değerlendirme değiştirilemez'; end if;
 new.updated_at=now();
 if new.submitted_at is null then return new; end if;
 for f in select jsonb_array_elements(original_fields) from public.marc_cases where id=new.case_id loop
  d=new.field_decisions->(f->>'id'); st=d->>'status';
  if d is null then continue; end if;
  if st is null or st not in ('correct','partial','wrong','extra','unknown','alternative','na') then raise exception 'Geçersiz değerlendirme durumu: %',f->>'tag'; end if;
  if st<>'correct' and length(btrim(coalesce(d->>'reason','')))=0 then raise exception 'Gerekçe zorunlu: %',f->>'tag'; end if;
  if st in ('partial','wrong','alternative') then
   c=d->'corrected';
   if c is null or c->>'tag' is distinct from f->>'tag' or c->>'id' is distinct from f->>'id' or (coalesce(c->>'value','')='' and coalesce(jsonb_array_length(c->'subs'),0)=0) then raise exception 'Düzeltilmiş alan gerekli: %',f->>'tag'; end if;
  end if;
 end loop;
 for a in select jsonb_array_elements(new.proposed_fields) loop
  if length(btrim(coalesce(a->>'reason','')))=0 or coalesce(a->'field'->>'tag','') !~ '^[0-9]{3}$' then raise exception 'Eksik alan önerisinin kodu ve gerekçesi gerekli'; end if;
 end loop;
 new.submitted_at=now();return new;
end $function$
;