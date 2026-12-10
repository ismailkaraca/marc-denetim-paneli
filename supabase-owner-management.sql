alter policy cases_create on public.marc_cases with check(created_by=(select auth.uid()) and exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
alter policy assets_create on public.marc_assets with check(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail') and exists(select 1 from public.marc_cases c where c.id=case_id) and split_part(object_path,'/',1)=case_id::text);
alter policy marc_source_insert on storage.objects with check(bucket_id='marc-source' and exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail') and exists(select 1 from public.marc_cases c where c.id::text=(storage.foldername(name))[1]));
create policy marc_owner_storage_read on storage.objects for select to authenticated using(bucket_id='marc-source' and exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
create policy marc_owner_storage_remove on storage.objects for delete to authenticated using(bucket_id='marc-source' and exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
alter table public.marc_corrections add column if not exists admin_edited_by uuid references public.marc_members(user_id),add column if not exists admin_edited_at timestamptz;
alter table public.marc_reviews add column if not exists admin_edited_by uuid references public.marc_members(user_id),add column if not exists admin_edited_at timestamptz;
create table public.marc_admin_log(id uuid primary key default gen_random_uuid(),actor_id uuid not null default auth.uid(),case_id uuid,entity_type text not null,entity_id text not null,operation text not null,created_at timestamptz not null default now());
create table public.marc_storage_cleanup(case_id uuid primary key,object_paths text[] not null,created_at timestamptz not null default now());
alter table public.marc_admin_log enable row level security;
alter table public.marc_storage_cleanup enable row level security;
revoke all on public.marc_admin_log,public.marc_storage_cleanup from public,anon,authenticated;
grant select,insert on public.marc_admin_log to authenticated;
grant select,insert,delete on public.marc_storage_cleanup to authenticated;
create policy owner_audit_read on public.marc_admin_log for select to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
create policy owner_audit_insert on public.marc_admin_log for insert to authenticated with check(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail') and actor_id=(select auth.uid()));
create policy owner_cleanup_all on public.marc_storage_cleanup for all to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail')) with check(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
grant update(title,model,model_version,app_version,prompt_version,produced_at,material_type,source_note,required_experts) on public.marc_cases to authenticated;
grant update(status,category,other_category,reason,source,suggestion,corrected_field) on public.marc_corrections to authenticated;
grant delete on public.marc_cases,public.marc_corrections,public.marc_reviews,public.marc_assignments,public.marc_assets,public.marc_gold,public.marc_issue_cases to authenticated;
create policy owner_case_update on public.marc_cases for update to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail')) with check(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
create policy owner_correction_update on public.marc_corrections for update to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail')) with check(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
create policy owner_review_read on public.marc_reviews for select to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
create policy owner_review_update on public.marc_reviews for update to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail')) with check(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
create policy owner_assignment_read on public.marc_assignments for select to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
create policy owner_issue_case_read on public.marc_issue_cases for select to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
create policy owner_cases_delete on public.marc_cases for delete to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
create policy owner_corrections_delete on public.marc_corrections for delete to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
create policy owner_reviews_delete on public.marc_reviews for delete to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
create policy owner_assignments_delete on public.marc_assignments for delete to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
create policy owner_assets_delete on public.marc_assets for delete to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
create policy owner_gold_delete on public.marc_gold for delete to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
create policy owner_issue_cases_delete on public.marc_issue_cases for delete to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
create or replace function marc_private.validate_correction() returns trigger language plpgsql security invoker set search_path='' as $$
declare f jsonb;
begin
 if TG_OP='INSERT' then
  select m.display_name into new.author_name from public.marc_members m where m.user_id=auth.uid() and m.active;
  if new.author_name is null then raise exception 'Etkin kullanıcı gerekli';end if;
 else
  if not (exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail')) then raise exception 'Yönetici yetkisi gerekli';end if;
  new.author_id=old.author_id;new.author_name=old.author_name;new.created_at=old.created_at;new.admin_edited_by=auth.uid();new.admin_edited_at=now();
 end if;
 select elem into f from public.marc_cases c cross join lateral jsonb_array_elements(c.original_fields) elem where c.id=new.case_id and elem->>'id'=new.field_id;
 new.original_field=f;
 if new.category='Diğer' and length(btrim(coalesce(new.other_category,'')))=0 then raise exception 'Diğer hata kategorisinin adı zorunlu';end if;
 if new.status<>'correct' and length(btrim(new.reason))=0 then raise exception 'Gerekçe zorunlu';end if;
 if new.status='missing' then
  if f is not null or new.corrected_field is null or coalesce(new.corrected_field->>'tag','') !~ '^[0-9]{3}$' then raise exception 'Eksik alan için yeni MARC alanı gerekli';end if;
 elsif f is null then raise exception 'Orijinal alan bulunamadı';
 elsif new.status in ('correct','partial','wrong','alternative') then
  if new.corrected_field is null or new.corrected_field->>'tag' is distinct from f->>'tag' then raise exception 'Doğru MARC girişi gerekli';end if;
  new.corrected_field=jsonb_set(new.corrected_field,'{id}',to_jsonb(new.field_id));
  if new.status='correct' and new.corrected_field<>f then raise exception 'Değişen alan doğru olarak işaretlenemez';end if;
 else new.corrected_field=null;
 end if;
 return new;
end $$;
create trigger marc_correction_admin_edit before update on public.marc_corrections for each row execute function marc_private.validate_correction();
create or replace function marc_private.check_review_submission() returns trigger language plpgsql security invoker set search_path='' as $$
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
  if st is null or st not in ('correct','partial','wrong','extra','unknown','alternative','na') then raise exception 'Geçersiz değerlendirme durumu: %',f->>'tag';end if;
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
end $$;
create function marc_private.admin_audit() returns trigger language plpgsql security invoker set search_path='' as $$
declare row_data jsonb;
begin
 if not (exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail')) then if TG_OP='DELETE' then return old;else return new;end if;end if;
 if TG_OP='DELETE' then row_data=to_jsonb(old);else row_data=to_jsonb(new);end if;
 insert into public.marc_admin_log(case_id,entity_type,entity_id,operation) values(coalesce(row_data->>'case_id',case when TG_TABLE_NAME='marc_cases' then row_data->>'id' end)::uuid,TG_TABLE_NAME,coalesce(row_data->>'id',row_data->>'expert_id',row_data->>'case_id',''),TG_OP);
 if TG_OP='DELETE' then return old;else return new;end if;
end $$;
revoke all on function marc_private.admin_audit() from public,anon,authenticated;
create trigger marc_cases_admin_audit after update or delete on public.marc_cases for each row execute function marc_private.admin_audit();
create trigger marc_corrections_admin_audit after update or delete on public.marc_corrections for each row execute function marc_private.admin_audit();
create trigger marc_reviews_admin_audit after update or delete on public.marc_reviews for each row execute function marc_private.admin_audit();
create function public.marc_owner_delete_case(p_case uuid,p_confirm text) returns jsonb language plpgsql security invoker set search_path='' as $$
declare paths text[]; 
begin
 if not (exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail')) then raise exception 'Yönetici yetkisi gerekli';end if;
 if p_confirm is distinct from 'SİL' then raise exception 'Silme onayı gerekli';end if;
 perform 1 from public.marc_cases where id=p_case for update;
 if not found then raise exception 'Kayıt bulunamadı';end if;
 select coalesce(array_agg(name),array[]::text[]) into paths from storage.objects where bucket_id='marc-source' and split_part(name,'/',1)=p_case::text;
 if cardinality(paths)>0 then insert into public.marc_storage_cleanup(case_id,object_paths) values(p_case,paths);end if;
 delete from public.marc_reviews where case_id=p_case;
 delete from public.marc_assignments where case_id=p_case;
 delete from public.marc_corrections where case_id=p_case;
 delete from public.marc_assets where case_id=p_case;
 delete from public.marc_gold where case_id=p_case;
 delete from public.marc_issue_cases where case_id=p_case;
 delete from public.marc_cases where id=p_case;
 return jsonb_build_object('deleted',true,'object_paths',paths);
end $$;
revoke all on function public.marc_owner_delete_case(uuid,text) from public,anon,authenticated;
grant execute on function public.marc_owner_delete_case(uuid,text) to authenticated;
