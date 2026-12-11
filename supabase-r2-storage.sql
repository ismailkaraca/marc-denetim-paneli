
alter table public.marc_assets add column if not exists storage_provider text not null default 'supabase' check(storage_provider in ('supabase','r2'));
grant insert(storage_provider),update(storage_provider) on public.marc_assets to authenticated;
create policy owner_asset_provider_update on public.marc_assets for update to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail')) with check(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
create or replace function public.marc_owner_delete_case(p_case uuid,p_confirm text) returns jsonb language plpgsql security invoker set search_path='' as $$
declare paths text[];
begin
 if not exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail') then raise exception 'Yönetici yetkisi gerekli';end if;
 if p_confirm is distinct from 'SİL' then raise exception 'Silme onayı gerekli';end if;
 perform 1 from public.marc_cases where id=p_case for update;
 if not found then raise exception 'Kayıt bulunamadı';end if;
 select coalesce(array_agg(path),array[]::text[]) into paths from (select name as path from storage.objects where bucket_id='marc-source' and split_part(name,'/',1)=p_case::text union select object_path from public.marc_assets where case_id=p_case) q;
 insert into public.marc_storage_cleanup(case_id,object_paths) values(p_case,paths);
 delete from public.marc_reviews where case_id=p_case;
 delete from public.marc_assignments where case_id=p_case;
 delete from public.marc_corrections where case_id=p_case;
 delete from public.marc_assets where case_id=p_case;
 delete from public.marc_gold where case_id=p_case;
 delete from public.marc_issue_cases where case_id=p_case;
 delete from public.marc_cases where id=p_case;
 return jsonb_build_object('deleted',true,'object_paths',paths,'cleanup_required',true);
end $$;
