alter table public.marc_members add column username text unique check(username is null or username ~ '^[a-z0-9][a-z0-9._-]{2,39}$');
create table public.marc_directory(user_id uuid primary key references public.marc_members(user_id),display_name text not null,username text,role text not null,active boolean not null);
alter table public.marc_directory enable row level security;
revoke all on public.marc_directory from anon,authenticated;
grant select on public.marc_directory to authenticated;
create policy directory_read on public.marc_directory for select to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active));
create function marc_private.sync_directory() returns trigger language plpgsql security definer set search_path='' as $$
begin insert into public.marc_directory(user_id,display_name,username,role,active) values(new.user_id,new.display_name,new.username,new.role,new.active) on conflict(user_id) do update set display_name=excluded.display_name,username=excluded.username,role=excluded.role,active=excluded.active;return new;end $$;
revoke all on function marc_private.sync_directory() from public,anon,authenticated;
create trigger marc_directory_sync after insert or update on public.marc_members for each row execute function marc_private.sync_directory();
insert into public.marc_directory select user_id,display_name,username,role,active from public.marc_members;
alter policy cases_read on public.marc_cases using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active));
alter policy reviews_read on public.marc_reviews using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and (expert_id=m.user_id or submitted_at is not null)));
alter policy assign_write on public.marc_assignments with check(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and (m.role in ('admin','adjudicator') or (m.role='expert' and expert_id=m.user_id))));
create table public.marc_corrections(id uuid primary key default gen_random_uuid(),case_id uuid not null references public.marc_cases(id),field_id text not null,author_id uuid not null default auth.uid() references public.marc_members(user_id),author_name text not null,created_at timestamptz not null default now(),status text not null check(status in ('correct','partial','wrong','missing','extra','unknown','alternative','na')),category text not null,other_category text,reason text not null,source text,suggestion text,original_field jsonb,corrected_field jsonb);
alter table public.marc_corrections enable row level security;
revoke all on public.marc_corrections from anon,authenticated;
grant select on public.marc_corrections to authenticated;
grant insert(case_id,field_id,status,category,other_category,reason,source,suggestion,corrected_field) on public.marc_corrections to authenticated;
create policy corrections_read on public.marc_corrections for select to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active));
create policy corrections_insert on public.marc_corrections for insert to authenticated with check(author_id=(select auth.uid()) and exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active));
create function marc_private.validate_correction() returns trigger language plpgsql security invoker set search_path='' as $$
declare f jsonb;
begin
 select m.display_name into new.author_name from public.marc_members m where m.user_id=auth.uid() and m.active;
 if new.author_name is null then raise exception 'Etkin kullanıcı gerekli';end if;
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
  if new.status='correct' and new.corrected_field<>f then raise exception 'Değişen alan doğru olarak işaretlenemez; kısmen doğru veya hatalı seçin';end if;
 else new.corrected_field=null;
 end if;
 return new;
end $$;
revoke all on function marc_private.validate_correction() from public,anon,authenticated;
create trigger marc_correction_guard before insert on public.marc_corrections for each row execute function marc_private.validate_correction();
create function marc_private.review_other_category() returns trigger language plpgsql security invoker set search_path='' as $$
begin
 if exists(select 1 from jsonb_each(new.field_decisions) d where d.value->>'category'='Diğer' and length(btrim(coalesce(d.value->>'other_category','')))=0) then raise exception 'Diğer hata kategorisinin adı zorunlu';end if;
 return new;
end $$;
revoke all on function marc_private.review_other_category() from public,anon,authenticated;
create trigger marc_review_other_guard before insert or update on public.marc_reviews for each row execute function marc_private.review_other_category();
grant select,insert,update on public.marc_members to service_role;
grant select on public.marc_directory to service_role;
