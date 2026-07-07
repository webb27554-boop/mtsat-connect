-- ========================================================================
-- รันไฟล์นี้ทั้งหมดใน Supabase Dashboard > SQL Editor > New query > Run
-- ========================================================================

-- ========================================================================
-- ล้างโครงสร้างตารางและฟังก์ชันเดิม (Clean Wipe Database)
-- ========================================================================
drop trigger if exists on_auth_user_created on auth.users cascade;
drop function if exists public.handle_new_user() cascade;
drop function if exists public.current_role_name() cascade;
drop function if exists public.redeem_invite(text) cascade;
drop function if exists public.create_invite(text, text, text, int, int) cascade;

drop table if exists public.files cascade;
drop table if exists public.posts cascade;
drop table if exists public.invites cascade;
drop table if exists public.profiles cascade;

-- ---------- ตาราง ----------

create table profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  name text,
  role text not null default 'member',        -- guest | member | officer | admin
  cohort_year text,
  position text,
  created_at timestamptz default now()
);

create table invites (
  id uuid primary key default gen_random_uuid(),
  code text unique not null,
  role text not null,                        -- member | officer | admin
  cohort_year text,
  position text,
  max_uses int not null default 1,
  used_count int not null default 0,
  status text not null default 'active',     -- active | used_up | revoked
  created_by uuid references profiles(id),
  created_at timestamptz default now(),
  expires_at timestamptz not null
);

create table posts (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  content text not null,
  tag text default 'ประกาศ',
  image_path text,                           -- path ใน storage bucket "public-media"
  author_name text not null,
  author_id uuid references profiles(id),
  published_at timestamptz default now()
);

create table files (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  file_type text,
  storage_path text not null,                -- path ใน storage bucket "secret-files"
  scope_cohort_year text,
  scope_position text,
  uploaded_by uuid references profiles(id),
  uploaded_at timestamptz default now()
);

-- ---------- Trigger: สร้าง profile อัตโนมัติทันทีที่มีคนสมัคร (role เริ่มต้น = member) ----------

create function handle_new_user() returns trigger as $$
begin
  insert into profiles (id, name, role)
  values (new.id, coalesce(new.raw_user_meta_data->>'name', ''), 'member');
  return new;
end;
$$ language plpgsql security definer set search_path = public;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure handle_new_user();

-- ---------- Helper: อ่าน role ของผู้ใช้ปัจจุบัน ----------

create function current_role_name() returns text as $$
  select role from profiles where id = auth.uid();
$$ language sql stable security definer set search_path = public;

-- ---------- RPC: แลกรหัสเชิญ (เรียกทันทีหลังสมัครสมาชิกสำเร็จ) ----------

create function redeem_invite(p_code text) returns json as $$
declare
  inv invites;
begin
  select * into inv from invites where code = upper(trim(p_code)) for update;

  if inv is null then
    return json_build_object('success', false, 'error', 'ไม่พบรหัสเชิญนี้');
  end if;
  if inv.status <> 'active' then
    return json_build_object('success', false, 'error', 'รหัสนี้ถูกใช้ครบแล้วหรือถูกยกเลิก');
  end if;
  if inv.expires_at < now() then
    return json_build_object('success', false, 'error', 'รหัสเชิญหมดอายุแล้ว');
  end if;
  if inv.used_count >= inv.max_uses then
    return json_build_object('success', false, 'error', 'รหัสนี้ถูกใช้ครบโควตาแล้ว');
  end if;

  update profiles
    set role = inv.role, cohort_year = inv.cohort_year, position = inv.position
    where id = auth.uid();

  update invites
    set used_count = inv.used_count + 1,
        status = case when inv.used_count + 1 >= inv.max_uses then 'used_up' else 'active' end
    where id = inv.id;

  return json_build_object('success', true, 'role', inv.role);
end;
$$ language plpgsql security definer set search_path = public;

-- ---------- RPC: สร้างรหัสเชิญ (เฉพาะ officer/admin, officer สร้างได้แค่ระดับ member) ----------

create function create_invite(
  p_role text, p_cohort_year text, p_position text,
  p_max_uses int, p_expires_days int
) returns json as $$
declare
  my_role text := current_role_name();
  new_code text;
begin
  if my_role not in ('officer', 'admin') then
    return json_build_object('success', false, 'error', 'ต้องเป็น officer หรือ admin เท่านั้น');
  end if;
  if p_role <> 'member' and my_role <> 'admin' then
    return json_build_object('success', false, 'error', 'เฉพาะ admin เท่านั้นที่สร้างรหัสระดับ officer/admin ได้');
  end if;

  new_code := upper(substr(md5(random()::text), 1, 4)) || '-' || upper(substr(md5(random()::text), 1, 4));

  insert into invites (code, role, cohort_year, position, max_uses, status, created_by, expires_at)
  values (new_code, p_role, nullif(p_cohort_year,''), nullif(p_position,''), p_max_uses, 'active', auth.uid(), now() + (p_expires_days || ' days')::interval);

  return json_build_object('success', true, 'code', new_code);
end;
$$ language plpgsql security definer set search_path = public;

-- ---------- Row Level Security ----------

alter table profiles enable row level security;
alter table invites enable row level security;
alter table posts enable row level security;
alter table files enable row level security;

-- profiles: อ่านของตัวเองได้เสมอ, officer/admin อ่านได้ทุกคน, ห้าม client แก้ role ตรง ๆ (ต้องผ่าน redeem_invite เท่านั้น)
create policy "read own or staff" on profiles for select
  using (auth.uid() = id or current_role_name() in ('officer','admin'));
create policy "users update own profile" on profiles for update
  using (auth.uid() = id)
  with check (auth.uid() = id and (role = (select role from public.profiles where id = auth.uid()) or current_role_name() = 'admin'));

-- invites: officer/admin อ่านได้, การสร้างทำผ่าน RPC create_invite เท่านั้น (ไม่เปิด insert ตรงจาก client)
create policy "staff read invites" on invites for select
  using (current_role_name() in ('officer','admin'));

-- posts: ทุกคนอ่านได้ (รวม anon), เขียน/แก้ไข/ลบเฉพาะ officer/admin
create policy "anyone read posts" on posts for select using (true);
create policy "staff write posts" on posts for insert
  with check (current_role_name() in ('officer','admin'));
create policy "staff update posts" on posts for update
  using (current_role_name() in ('officer','admin'))
  with check (current_role_name() in ('officer','admin'));
create policy "staff delete posts" on posts for delete
  using (current_role_name() in ('officer','admin'));

-- files: ให้เฉพาะ officer และ admin เท่านั้นที่มีสิทธิ์อ่านไฟล์; เขียน/ลบเฉพาะ admin
create policy "staff read files" on files for select
  using (current_role_name() in ('officer','admin'));
create policy "admin write files" on files for insert
  with check (current_role_name() = 'admin');
create policy "admin delete files" on files for delete
  using (current_role_name() = 'admin');

-- ---------- Revoke/Grant Execution Permissions (Supabase Linter warnings) ----------

-- Revoke default public execution from trigger function
revoke execute on function public.handle_new_user() from public, anon, authenticated;

-- Revoke default public execution from create_invite
revoke execute on function public.create_invite(text, text, text, int, int) from public, anon, authenticated;
grant execute on function public.create_invite(text, text, text, int, int) to authenticated;

-- ---------- Seed Initial Data ----------
insert into public.invites (code, role, max_uses, used_count, status, expires_at)
values ('ADMIN-SEED', 'admin', 10, 0, 'active', now() + interval '30 days');
