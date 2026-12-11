
create or replace function marc_private.check_gold_review_basis() returns trigger language plpgsql set search_path='' as $$
declare basis jsonb;
begin
 if tg_op='INSERT' or new.decisions is distinct from old.decisions or new.final_fields is distinct from old.final_fields or new.rationale is distinct from old.rationale then
  select coalesce(jsonb_object_agg(expert_id::text,review_revision),'{}'::jsonb) into basis from public.marc_reviews where case_id=new.case_id and submitted_at is not null;
  if new.decisions->'review_basis' is distinct from basis then raise exception 'Uzman değerlendirmeleri değişmiş veya onay temeli eksik. Nihai karşılaştırmayı yeniden açın.' using errcode='40001';end if;
 end if;
 return new;
end $$;
drop function marc_private.review_basis(uuid);
