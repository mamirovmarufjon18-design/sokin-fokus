-- Sokin Fokus: Supabase baza va xavfsizlik (RLS) tuzilmasi
-- Ushbu SQL kodni Supabase Dashboard -> SQL Editor ichiga tashlab ishga tushiring.
-- MUHIM: Pastdagi 'ADMIN_EMAILINGIZ@gmail.com' o'rniga o'zingizning admin emailingizni yozing!

create table if not exists public.admin_users (
  email text primary key
);

insert into public.admin_users (email)
values ('ADMIN_EMAILINGIZ@gmail.com')
on conflict (email) do nothing;

create table if not exists public.site_settings (
  id integer primary key default 1,
  announcement text not null default 'Kunlik fokus va dars tartibingizga xush kelibsiz!',
  wordrecall_url text not null default 'https://wordrecalluz.netlify.app/',
  schedule_rule jsonb not null default '{"enabled": true, "startTime": "09:00", "endTime": "11:00"}'::jsonb,
  blocked_app_ids jsonb not null default '["instagram", "tiktok"]'::jsonb,
  study_resources jsonb not null default '[{"id":"wordrecall","title":"WordRecallUZ","subtitle":"4000 Essential English Words","url":"https://wordrecalluz.netlify.app/"}]'::jsonb,
  updated_at timestamptz not null default now()
);

create table if not exists public.tasks (
  id text primary key,
  title text not null,
  start_time text not null,
  end_time text not null default '',
  block_distractions boolean not null default true,
  sort_order integer not null default 0,
  updated_at timestamptz not null default now()
);

-- Boshlang'ich sozlamalar va vazifalar
insert into public.site_settings (id)
values (1)
on conflict (id) do nothing;

insert into public.tasks (id, title, start_time, end_time, block_distractions, sort_order)
values
  ('1', 'Ertalabki uyg''onish, nonushta va kun rejasi', '07:00', '08:00', false, 0),
  ('2', 'Asosiy ish va chuqur diqqat vaqti', '09:00', '11:30', true, 1),
  ('3', 'Yarim soat dars tayyorlash (WordRecallUZ)', '11:30', '12:00', true, 2),
  ('4', 'Tushlik va dam olish tanaffusi', '12:00', '13:00', false, 3),
  ('5', 'Qo''shimcha ishlar va kunlik yakun', '13:00', '14:00', true, 4)
on conflict (id) do nothing;

-- Row Level Security (RLS): hamma faqat o'qiy oladi, faqat admin_users jadvalidagi Admin yoza oladi
alter table public.admin_users enable row level security;
alter table public.site_settings enable row level security;
alter table public.tasks enable row level security;

-- admin_users jadvaliga tashqaridan kirish yopiq
drop policy if exists "No public access to admin_users" on public.admin_users;
create policy "No public access to admin_users"
  on public.admin_users for select
  to authenticated
  using (lower(email) = lower(coalesce(auth.jwt() ->> 'email', '')));

-- Ommaviy o'qish (faqat ko'rish)
drop policy if exists "Public can read site_settings" on public.site_settings;
create policy "Public can read site_settings"
  on public.site_settings for select
  to anon, authenticated
  using (true);

drop policy if exists "Public can read tasks" on public.tasks;
create policy "Public can read tasks"
  on public.tasks for select
  to anon, authenticated
  using (true);

-- Faqat admin_users ro'yxatidagi Admin yozishi mumkin
drop policy if exists "Admin can write site_settings" on public.site_settings;
create policy "Admin can write site_settings"
  on public.site_settings for all
  to authenticated
  using (
    exists (
      select 1 from public.admin_users a
      where lower(a.email) = lower(coalesce(auth.jwt() ->> 'email', ''))
    )
  )
  with check (
    exists (
      select 1 from public.admin_users a
      where lower(a.email) = lower(coalesce(auth.jwt() ->> 'email', ''))
    )
  );

drop policy if exists "Admin can write tasks" on public.tasks;
create policy "Admin can write tasks"
  on public.tasks for all
  to authenticated
  using (
    exists (
      select 1 from public.admin_users a
      where lower(a.email) = lower(coalesce(auth.jwt() ->> 'email', ''))
    )
  )
  with check (
    exists (
      select 1 from public.admin_users a
      where lower(a.email) = lower(coalesce(auth.jwt() ->> 'email', ''))
    )
  );
