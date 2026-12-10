
alter table public.marc_cases add column if not exists blind_review boolean not null default false, add column if not exists work_key text;
grant update(blind_review,work_key) on public.marc_cases to authenticated;
grant insert(work_key,blind_review) on public.marc_cases to authenticated;
alter table public.marc_admin_log add column if not exists before_data jsonb, add column if not exists after_data jsonb;
create or replace function marc_private.admin_audit() returns trigger language plpgsql security invoker set search_path='' as $$
declare b jsonb; a jsonb; r jsonb;
begin
 if not (exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail')) then if TG_OP='DELETE' then return old;else return new;end if;end if;
 if TG_OP<>'INSERT' then b=to_jsonb(old);end if;
 if TG_OP<>'DELETE' then a=to_jsonb(new);end if;
 r=coalesce(a,b);
 insert into public.marc_admin_log(case_id,entity_type,entity_id,operation,before_data,after_data) values(coalesce(r->>'case_id',case when TG_TABLE_NAME='marc_cases' then r->>'id' end)::uuid,TG_TABLE_NAME,coalesce(r->>'id',r->>'expert_id',r->>'case_id',''),TG_OP,b,a);
 if TG_OP='DELETE' then return old;else return new;end if;
end $$;
create trigger marc_gold_audit after insert or update or delete on public.marc_gold for each row execute function marc_private.admin_audit();
grant insert(case_id,approved_by,final_fields,decisions,rationale,dataset_split),update(final_fields,decisions,rationale,dataset_split,approved_at) on public.marc_gold to authenticated;
create policy owner_gold_insert on public.marc_gold for insert to authenticated with check(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail') and approved_by=(select auth.uid()));
create policy owner_gold_update on public.marc_gold for update to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail')) with check(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
create function marc_private.gold_validate() returns trigger language plpgsql security invoker set search_path='' as $$
declare n int; required_n int; f jsonb; original jsonb; k text;
begin
 if not (exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail')) then raise exception 'Yönetici gerekli';end if;
 select required_experts,original_fields into required_n,original from public.marc_cases where id=new.case_id;
 select count(*) into n from public.marc_reviews where case_id=new.case_id and submitted_at is not null and (field_decisions<>'{}'::jsonb or proposed_fields<>'[]'::jsonb);
 if n<required_n and length(btrim(coalesce(new.decisions->>'override_reason','')))=0 then raise exception 'Uzman sayısı yetersiz; açık istisna gerekçesi gerekli';end if;
 if (select count(*) from jsonb_array_elements(new.final_fields) x where x->>'tag'='LDR')<>1 then raise exception 'Bir LDR gerekli';end if;
 if (select count(*) from jsonb_array_elements(new.final_fields))<>(select count(distinct x->>'id') from jsonb_array_elements(new.final_fields) x) then raise exception 'Alan kimlikleri benzersiz olmalı';end if;
 for f in select jsonb_array_elements(new.final_fields) loop
 if coalesce(f->>'tag','') !~ '^(LDR|[0-9]{3})$' or coalesce(f->>'id','')='' then raise exception 'Alan biçimi geçersiz';end if;
 if f->>'tag'='LDR' and length(coalesce(f->>'value',''))<>24 then raise exception 'LDR 24 karakter olmalı';end if;
 if f->>'tag'='008' and length(coalesce(f->>'value',''))<>40 then raise exception '008 40 karakter olmalı';end if;
 if f->>'tag' !~ '^(LDR|00[1-9])$' and (coalesce(jsonb_typeof(f->'subs'),'')<>'array' or jsonb_array_length(f->'subs')=0) then raise exception 'Alt alan gerekli';end if;
 end loop;
 for f in select jsonb_array_elements(original) loop
 k=f->>'id';if not (coalesce(new.decisions->'fields','{}'::jsonb)?k) then raise exception 'Orijinal alan için nihai karar eksik: %',f->>'tag';end if;
 end loop;
 new.approved_at=now();return new;
end $$;
revoke all on function marc_private.gold_validate() from public,anon,authenticated;
create trigger marc_gold_validate before insert or update on public.marc_gold for each row execute function marc_private.gold_validate();
-- Blind review is released by the owner turning it off; no recursive review RLS.
alter policy reviews_read on public.marc_reviews using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active) and (expert_id=(select auth.uid()) or (submitted_at is not null and exists(select 1 from public.marc_cases c where c.id=case_id and not c.blind_review))));
alter policy corrections_read on public.marc_corrections using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active) and (author_id=(select auth.uid()) or exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail') or exists(select 1 from public.marc_cases c where c.id=case_id and not c.blind_review)));
alter policy gold_read on public.marc_gold using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active) and (exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail') or exists(select 1 from public.marc_cases c where c.id=case_id and not c.blind_review)));
create table public.marc_rules(id uuid primary key default gen_random_uuid(),title text not null,scope text not null check(scope in ('MARC21','RDA','LOCAL')),tag text,rule_text text not null,source text,version text not null default '1',active boolean not null default true,created_at timestamptz not null default now());
create table public.marc_comments(id uuid primary key default gen_random_uuid(),case_id uuid not null references public.marc_cases(id) on delete cascade,field_id text not null,author_id uuid not null default auth.uid() references public.marc_members(user_id),body text not null check(length(btrim(body)) between 1 and 8000),created_at timestamptz not null default now());
create table public.marc_evidence(id uuid primary key default gen_random_uuid(),case_id uuid not null references public.marc_cases(id) on delete cascade,asset_id uuid not null references public.marc_assets(id) on delete cascade,field_id text not null,author_id uuid not null default auth.uid() references public.marc_members(user_id),x numeric not null,y numeric not null,w numeric not null,h numeric not null,note text,created_at timestamptz not null default now(),check(x>=0 and y>=0 and w>0 and h>0 and x+w<=1 and y+h<=1));
create table public.marc_regression_runs(id uuid primary key default gen_random_uuid(),case_id uuid not null references public.marc_cases(id) on delete cascade,created_by uuid not null default auth.uid() references public.marc_members(user_id),app_version text not null,reference_snapshot jsonb not null,candidate_snapshot jsonb not null,results jsonb not null,created_at timestamptz not null default now());
create table public.marc_profiles(id uuid primary key default gen_random_uuid(),name text not null,description text,required_tags text[] not null default '{}',excluded_tags text[] not null default '{}',created_at timestamptz not null default now());
alter table public.marc_rules enable row level security;revoke all on public.marc_rules from public,anon,authenticated;grant select on public.marc_rules to authenticated;
alter table public.marc_comments enable row level security;revoke all on public.marc_comments from public,anon,authenticated;grant select on public.marc_comments to authenticated;
alter table public.marc_evidence enable row level security;revoke all on public.marc_evidence from public,anon,authenticated;grant select on public.marc_evidence to authenticated;
alter table public.marc_regression_runs enable row level security;revoke all on public.marc_regression_runs from public,anon,authenticated;grant select on public.marc_regression_runs to authenticated;
alter table public.marc_profiles enable row level security;revoke all on public.marc_profiles from public,anon,authenticated;grant select on public.marc_profiles to authenticated;
grant insert,update,delete on public.marc_rules to authenticated;create policy rules_read on public.marc_rules for select to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active));create policy rules_owner_write on public.marc_rules for all to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail')) with check(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
grant insert,update,delete on public.marc_profiles to authenticated;create policy profiles_read on public.marc_profiles for select to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active));create policy profiles_owner_write on public.marc_profiles for all to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail')) with check(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
grant insert,delete on public.marc_comments to authenticated;create policy comments_read on public.marc_comments for select to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active) and (exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail') or author_id=(select auth.uid()) or exists(select 1 from public.marc_cases c where c.id=case_id and not c.blind_review)));create policy comments_insert on public.marc_comments for insert to authenticated with check(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active) and author_id=(select auth.uid()) and exists(select 1 from public.marc_cases c where c.id=case_id));create policy comments_owner_delete on public.marc_comments for delete to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
grant insert,delete on public.marc_evidence to authenticated;create policy evidence_read on public.marc_evidence for select to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active) and (exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail') or author_id=(select auth.uid()) or exists(select 1 from public.marc_cases c where c.id=case_id and not c.blind_review)));create policy evidence_insert on public.marc_evidence for insert to authenticated with check(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active) and author_id=(select auth.uid()) and exists(select 1 from public.marc_cases c where c.id=case_id and exists(select 1 from public.marc_assets a where a.id=asset_id and a.case_id=c.id)));create policy evidence_owner_delete on public.marc_evidence for delete to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
grant insert,delete on public.marc_regression_runs to authenticated;
create policy regression_read on public.marc_regression_runs for select to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
create policy regression_insert on public.marc_regression_runs for insert to authenticated with check(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail') and created_by=(select auth.uid()));
create policy regression_delete on public.marc_regression_runs for delete to authenticated using(exists(select 1 from public.marc_members m where m.user_id=(select auth.uid()) and m.active and m.role='admin' and m.username='ismail'));
grant update(display_name,active) on public.marc_members to authenticated;
create policy owner_member_read on public.marc_members for select to authenticated using(user_id=(select auth.uid()));
-- Avoid recursive RLS on membership; use verified owner identity for target update, owner cannot deactivate own account.
create policy owner_member_update on public.marc_members for update to authenticated using((select auth.uid())='a1580fb1-8a43-4354-86ab-2a5810856ec8'::uuid and username<>'ismail') with check((select auth.uid())='a1580fb1-8a43-4354-86ab-2a5810856ec8'::uuid and username<>'ismail');
-- Membership update is performed by existing account administration edge function instead of direct API.
drop policy owner_member_update on public.marc_members;
drop policy owner_member_read on public.marc_members;
revoke update(display_name,active) on public.marc_members from authenticated;
create index if not exists marc_comments_case_idx on public.marc_comments(case_id);
create index if not exists marc_evidence_case_idx on public.marc_evidence(case_id);
create index if not exists marc_regression_case_idx on public.marc_regression_runs(case_id);
