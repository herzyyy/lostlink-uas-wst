-- 001: Skema dasar LostLink (10 tabel + index utama & aturan R-05)
create extension if not exists "pgcrypto";

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text unique,
  full_name text not null,
  role text not null default 'user' check (role in ('user', 'admin')),
  phone text,
  avatar_url text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.categories (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  slug text not null unique,
  created_at timestamptz not null default now()
);

create table if not exists public.locations (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  area text,
  created_at timestamptz not null default now()
);

create table if not exists public.items (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  category_id uuid references public.categories(id) on delete set null,
  location_id uuid references public.locations(id) on delete set null,
  type text not null check (type in ('lost', 'found')),
  title text not null,
  description text not null,
  incident_date date not null,
  status text not null default 'open' check (status in ('open', 'matched', 'claimed', 'resolved', 'archived')),
  contact_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.item_secrets (
  item_id uuid primary key references public.items(id) on delete cascade,
  secret_detail text not null,
  created_at timestamptz not null default now()
);

create table if not exists public.item_photos (
  id uuid primary key default gen_random_uuid(),
  item_id uuid not null references public.items(id) on delete cascade,
  storage_path text not null,
  public_url text,
  sort_order int not null default 1 check (sort_order between 1 and 3),
  created_at timestamptz not null default now()
);

create table if not exists public.claims (
  id uuid primary key default gen_random_uuid(),
  item_id uuid not null references public.items(id) on delete cascade,
  lost_item_id uuid references public.items(id) on delete set null,
  claimant_id uuid not null references public.profiles(id) on delete cascade,
  proof_note text not null,
  proof_photo_url text,
  admin_note text,
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  reviewed_by uuid references public.profiles(id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.comments (
  id uuid primary key default gen_random_uuid(),
  item_id uuid not null references public.items(id) on delete cascade,
  author_id uuid not null references public.profiles(id) on delete cascade,
  body text not null,
  created_at timestamptz not null default now()
);

create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  title text not null,
  message text not null,
  link text,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.matches (
  id uuid primary key default gen_random_uuid(),
  lost_item_id uuid not null references public.items(id) on delete cascade,
  found_item_id uuid not null references public.items(id) on delete cascade,
  score int not null check (score between 0 and 100),
  created_at timestamptz not null default now(),
  unique (lost_item_id, found_item_id),
  check (lost_item_id <> found_item_id)
);

create index if not exists idx_items_type_status on public.items(type, status);
create index if not exists idx_items_category_location on public.items(category_id, location_id);
create index if not exists idx_claims_item_id on public.claims(item_id);
create unique index if not exists idx_claims_one_pending_per_user
  on public.claims(item_id, claimant_id)
  where status = 'pending';
create index if not exists idx_comments_item_id on public.comments(item_id);
create index if not exists idx_notifications_user_read on public.notifications(user_id, is_read);
create index if not exists idx_matches_lost_item on public.matches(lost_item_id);
create index if not exists idx_matches_found_item on public.matches(found_item_id);
