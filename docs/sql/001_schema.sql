-- CampusVault database. Run once in Supabase: SQL Editor > New query > Run.
begin;

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  role text not null default 'student' check (role in ('student','admin')),
  created_at timestamptz not null default now()
);

create table public.subjects (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  name text not null,
  department text not null,
  semester int not null check (semester between 1 and 10)
);

create table public.resources (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 3 and 120),
  kind text not null check (kind in ('note','paper')),
  subject_id uuid not null references public.subjects(id),
  exam_year int check (exam_year between 2000 and 2100),
  exam_type text check (exam_type in ('mid','end','supplementary')),
  file_path text not null unique,
  file_size int not null check (file_size between 1 and 10485760),
  uploader_id uuid not null default auth.uid()
    references public.profiles(id) on delete cascade,
  status text not null default 'pending'
    check (status in ('pending','approved','rejected')),
  reject_reason text,
  download_count int not null default 0,
  created_at timestamptz not null default now(),
  check (kind = 'note' or (exam_year is not null and exam_type is not null))
);

create index resources_browse_idx
  on public.resources (status, kind, subject_id, created_at desc);

-- Create a profile row for every new user
create function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, full_name)
  values (new.id, new.raw_user_meta_data->>'full_name');
  return new;
end $$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

create function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles where id = auth.uid() and role = 'admin');
$$;

create function public.count_download(p_id uuid)
returns void language sql security definer set search_path = public as $$
  update resources set download_count = download_count + 1
  where id = p_id and status = 'approved';
$$;

-- Table access for signed-in users only
revoke all on public.profiles, public.subjects, public.resources
  from anon, authenticated;
grant select on public.profiles to authenticated;
grant select, insert, update, delete on public.subjects to authenticated;
grant select, insert, update, delete on public.resources to authenticated;
revoke all on function public.count_download(uuid) from public, anon;
grant execute on function public.count_download(uuid) to authenticated;
grant execute on function public.is_admin() to authenticated;

-- Row level security
alter table public.profiles enable row level security;
alter table public.subjects enable row level security;
alter table public.resources enable row level security;

create policy profiles_read on public.profiles for select to authenticated
  using (id = auth.uid() or public.is_admin());

create policy subjects_read on public.subjects for select to authenticated
  using (true);
create policy subjects_admin on public.subjects for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

create policy resources_read on public.resources for select to authenticated
  using (status = 'approved' or uploader_id = auth.uid() or public.is_admin());
create policy resources_add on public.resources for insert to authenticated
  with check (
    uploader_id = auth.uid()
    and status = 'pending'
    and reject_reason is null
    and download_count = 0
    and file_path like auth.uid()::text || '/%'
  );
create policy resources_review on public.resources for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy resources_remove on public.resources for delete to authenticated
  using (public.is_admin() or (uploader_id = auth.uid() and status <> 'approved'));

-- Private file bucket: PDF only, 10 MB
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('files', 'files', false, 10485760, array['application/pdf']);

create policy files_add on storage.objects for insert to authenticated
  with check (bucket_id = 'files'
    and (storage.foldername(name))[1] = auth.uid()::text);

create policy files_read on storage.objects for select to authenticated
  using (bucket_id = 'files' and (
    (storage.foldername(name))[1] = auth.uid()::text
    or public.is_admin()
    or exists (select 1 from public.resources r
               where r.file_path = storage.objects.name and r.status = 'approved')
  ));

create policy files_remove on storage.objects for delete to authenticated
  using (bucket_id = 'files' and (
    public.is_admin()
    or ((storage.foldername(name))[1] = auth.uid()::text
        and not exists (select 1 from public.resources r
          where r.file_path = storage.objects.name and r.status = 'approved'))
  ));

-- Sample subjects. Replace with your university's real ones.
insert into public.subjects (code, name, department, semester) values
  ('CS101', 'Programming Fundamentals', 'CSE', 1),
  ('CS201', 'Data Structures', 'CSE', 3),
  ('CS301', 'Database Management Systems', 'CSE', 5),
  ('EC201', 'Digital Electronics', 'ECE', 3),
  ('MA101', 'Engineering Mathematics I', 'Common', 1);

commit;
