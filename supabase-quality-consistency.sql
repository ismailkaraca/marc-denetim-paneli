
-- Group split isolation, and consistent decisions for approval. 
create function marc_private.gold_consistency() returns trigger language plpgsql security invoker set search_path='' as $$
declare work text; f jsonb; d jsonb; final jsonb;
begin
 select work_key into work from public.marc_cases where id=new.case_id;
 if new.dataset_split<>'unassigned' and work is not null then
  perform pg_advisory_xact_lock(hashtextextended(work,0));
  if exists(select 1 from public.marc_gold g join public.marc_cases c on c.id=g.case_id where c.work_key=work and g.case_id<>new.case_id and g.dataset_split<>'unassigned' and g.dataset_split<>new.dataset_split) then raise exception 'Aynı eser farklı veri kümelerine ayrılamaz';end if;
 end if;
 for f in select jsonb_array_elements(original_fields) from public.marc_cases where id=new.case_id loop
  d:=new.decisions->'fields'->(f->>'id');
  if coalesce(d->>'choice','')='' then raise exception 'Nihai karar seçimi gerekli: %',f->>'tag';end if;
  select x into final from jsonb_array_elements(new.final_fields) x where x->>'id'=f->>'id';
  if d->>'choice'='remove' and final is not null then raise exception 'Kaldırılan alan sonuçta bulunuyor';end if;
  if d->>'choice'<>'remove' and d->'final'='null'::jsonb and final is not null then raise exception 'Kaldırılan alan sonuçta bulunuyor';end if;
  if d->'final' is not null and d->'final'<>'null'::jsonb and (final is null or final<>d->'final') then raise exception 'Nihai karar ve son alan uyuşmuyor';end if;
  if final is not null and final->>'tag'<>f->>'tag' then raise exception 'Orijinal kod değiştirilemez';end if;
 end loop;
 return new;
end $$;
revoke all on function marc_private.gold_consistency() from public,anon,authenticated;
create trigger marc_gold_consistency before insert or update on public.marc_gold for each row execute function marc_private.gold_consistency();
-- Keep previous values on UPDATE only. Permanent record deletion should not retain content snapshots.
create or replace function marc_private.admin_audit() returns trigger language plpgsql security invoker set search_path='' as $$
declare b jsonb; a jsonb; r jsonb;
begin
 if not exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail') then if TG_OP='DELETE' then return old;else return new;end if;end if;
 if TG_OP<>'INSERT' then b=to_jsonb(old);end if;
 if TG_OP<>'DELETE' then a=to_jsonb(new);end if;
 r=coalesce(a,b);
 insert into public.marc_admin_log(case_id,entity_type,entity_id,operation,before_data,after_data) values(coalesce(r->>'case_id',case when TG_TABLE_NAME='marc_cases' then r->>'id' end)::uuid,TG_TABLE_NAME,coalesce(r->>'id',r->>'expert_id',r->>'case_id',''),TG_OP,case when TG_OP='UPDATE' then b end,case when TG_OP='UPDATE' then a end);
 if TG_OP='DELETE' then return old;else return new;end if;
end $$;
-- Validate annotation targets; prevent evidence references to missing original field.
create function marc_private.annotation_validate() returns trigger language plpgsql security invoker set search_path='' as $$
begin
 if not exists(select 1 from public.marc_cases c cross join lateral jsonb_array_elements(c.original_fields) f where c.id=new.case_id and f->>'id'=new.field_id) then raise exception 'MARC alanı bulunamadı';end if;
 return new;
end $$;
revoke all on function marc_private.annotation_validate() from public,anon,authenticated;
create trigger marc_comment_validate before insert on public.marc_comments for each row execute function marc_private.annotation_validate();
create trigger marc_evidence_validate before insert on public.marc_evidence for each row execute function marc_private.annotation_validate();
create index if not exists marc_cases_work_key_idx on public.marc_cases(work_key);
