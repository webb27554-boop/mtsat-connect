# MTSAT Connect — เวอร์ชัน Supabase (ไม่ต้องผูกบัตรเลย)

Supabase คือ Auth + Database (Postgres) + Storage + Edge Functions ในตัวเดียว
คล้าย Firebase แต่ **free tier ไม่ต้องผูกบัตรเครดิต** เลย (ยืนยันแล้วว่า Storage
รวมอยู่ใน free tier ด้วย ต่างจาก Firebase ที่บังคับ Blaze ตั้งแต่ ก.พ. 2026)

## 1) สมัคร Supabase + สร้างโปรเจกต์
1. ไปที่ https://supabase.com → Sign up (ไม่ต้องกรอกบัตร)
2. สร้าง **New project** ตั้งชื่อ เช่น `mtsat-connect`
3. ตั้งรหัสผ่านฐานข้อมูล (เก็บไว้ เผื่อต้องใช้ทีหลัง) → รอสัก 1-2 นาทีให้โปรเจกต์พร้อม

## 2) รัน schema.sql
1. ในเมนูซ้ายของ Supabase Dashboard เลือก **SQL Editor**
2. กด **New query**
3. เปิดไฟล์ `supabase/schema.sql` ในโปรเจกต์นี้ คัดลอกทั้งหมด → แปะในช่อง SQL Editor
4. กด **Run** — จะสร้างตาราง, RLS policies, และฟังก์ชัน `redeem_invite` / `create_invite` ให้ครบ

## 3) เปิดใช้งาน Storage buckets
1. เมนูซ้าย > **Storage** > **New bucket**
2. สร้าง bucket ชื่อ `public-media` → ตั้งเป็น **Public bucket** (เพราะเป็นรูปประกาศที่ทุกคนดูได้)
3. สร้าง bucket ชื่อ `secret-files` → ตั้งเป็น **Public bucket** เช่นกัน (เข้าใจง่ายที่สุดสำหรับเริ่มต้น
   เพราะ RLS ที่ตาราง `files` ควบคุมว่าใครเห็น "รายการ" ไฟล์ในหน้าเว็บอยู่แล้ว ถ้าอยากป้องกันการเดา URL
   ตรง ๆ ในอนาคต ค่อยเปลี่ยนเป็น private bucket + signed URL ทีหลังได้)

## 4) ปิด Email confirmation (ให้สมัครแล้วใช้งานได้ทันที ไม่ต้องกด verify email)
1. เมนูซ้าย > **Authentication** > **Providers** > **Email**
2. ปิดสวิตช์ **Confirm email**
(หมายเหตุ: ถ้าอยากได้ความปลอดภัยสูงขึ้นภายหลัง ค่อยเปิดกลับมาได้ แล้วปรับ `register.html`
ให้รอ confirm ก่อน redeem invite)

## 5) เอาค่า config มาใส่ในโค้ด
1. เมนูซ้าย > **Project Settings** > **API**
2. คัดลอก **Project URL** และ **anon public key**
3. เปิดไฟล์ `public/js/supabase-client.js` แทนที่ `YOUR_PROJECT_REF` และ `YOUR_ANON_PUBLIC_KEY`

## 6) สร้าง admin คนแรกด้วยมือ (ครั้งเดียว)
ระบบต้องมี admin อยู่ก่อนถึงจะออกรหัสระดับ officer/admin ได้
1. ไปที่ SQL Editor รันคำสั่งนี้เพื่อสร้าง invite แรกด้วยมือ:
```sql
insert into invites (code, role, max_uses, used_count, status, expires_at)
values ('ADMIN-SEED', 'admin', 1, 0, 'active', now() + interval '30 days');
```
2. เปิดหน้าเว็บ `register.html` กรอกรหัส `ADMIN-SEED` เพื่อสมัครเป็น admin คนแรก
3. หลังจากนี้ใช้หน้า `/admin.html` ออกรหัสเชิญให้คนอื่นได้ตามปกติ

## 7) ดูหน้าเว็บทดสอบในเครื่อง
```bash
cd public
python3 -m http.server 8000
```
เปิดเบราว์เซอร์ไปที่ `http://localhost:8000`

## 8) Deploy ให้คนอื่นเข้าใช้งานจริง (ไม่ต้องผูกบัตรเช่นกัน)
เลือกอย่างใดอย่างหนึ่ง (ฟรีทั้งคู่ ไม่ต้องผูกบัตร):
- **Cloudflare Pages**: `wrangler pages deploy public --project-name=mtsat-connect`
- **Netlify**: ลาก-วางโฟลเดอร์ `public` ที่ https://app.netlify.com/drop
- **Vercel**: `vercel deploy public`

## โครงสร้างไฟล์
```
supabase/schema.sql      ตาราง + RLS + ฟังก์ชัน redeem_invite/create_invite
public/
  index.html             ประกาศ (public feed)
  login.html             เข้าสู่ระบบ
  register.html          กรอกรหัสเชิญ + สมัครสมาชิก
  dashboard.html         ห้องลับ - ไฟล์กรองด้วย RLS ตาม scope, admin เท่านั้นแปะไฟล์ได้
  admin.html             โพสต์ประกาศ (แนบรูปได้) + ออกรหัสเชิญ
  js/supabase-client.js  <-- ใส่ Project URL + anon key ตรงนี้
```

## หมายเหตุความปลอดภัย
- การกรองไฟล์ในห้องลับทำที่ **RLS (Row Level Security) ในฐานข้อมูลจริง** ไม่ใช่แค่ซ่อนใน UI —
  ต่อให้เปิด dev tools แก้โค้ด JS ก็ดึงข้อมูลที่ไม่มีสิทธิ์ไม่ได้
- การแลกรหัสเชิญและสร้างรหัสเชิญทำผ่าน RPC function (`security definer`) เท่านั้น
  ไม่เปิดให้ client เขียนตาราง `invites` ตรง ๆ ป้องกันการปลอมหรือแก้ role เอง
- officer สร้าง invite ได้แค่ role "member"; มีแค่ admin ที่สร้างระดับ officer/admin ได้
- admin เท่านั้นที่แปะไฟล์ในห้องลับได้ (บังคับด้วย RLS policy "admin write files")
