-- 003: Delta idempotent (aman dijalankan ulang pada DB lama maupun DB yang sudah kena 001 + 002)
create table if not exists public.matches (
  id uuid primary key default gen_random_uuid(),
  lost_item_id uuid not null references public.items(id) on delete cascade,
  found_item_id uuid not null references public.items(id) on delete cascade,
  score int not null check (score between 0 and 100),
  created_at timestamptz not null default now(),
  unique (lost_item_id, found_item_id),
  check (lost_item_id <> found_item_id)
);

create index if not exists idx_matches_lost_item on public.matches(lost_item_id);
create index if not exists idx_matches_found_item on public.matches(found_item_id);

alter table public.matches enable row level security;

drop policy if exists "matches_select_involved_or_admin" on public.matches;
create policy "matches_select_involved_or_admin" on public.matches
  for select using (
    public.is_admin()
    or exists (
      select 1 from public.items i
      where i.id in (lost_item_id, found_item_id)
        and i.reporter_id = auth.uid()
    )
  );

alter table public.claims
  add column if not exists admin_note text,
  add column if not exists lost_item_id uuid references public.items(id) on delete set null,
  add column if not exists proof_photo_url text;

create unique index if not exists idx_claims_one_pending_per_user
  on public.claims(item_id, claimant_id)
  where status = 'pending';

alter table public.profiles
  add column if not exists email text unique;

drop policy if exists "items_delete_owner_or_admin" on public.items;
create policy "items_delete_owner_or_admin" on public.items
  for delete using (auth.uid() = reporter_id or public.is_admin());

drop policy if exists "item_photos_delete_owner_or_admin" on public.item_photos;
create policy "item_photos_delete_owner_or_admin" on public.item_photos
  for delete using (
    public.is_admin()
    or exists (
      select 1 from public.items i
      where i.id = item_id and i.reporter_id = auth.uid()
    )
  );

drop policy if exists "comments_delete_owner_or_admin" on public.comments;
create policy "comments_delete_owner_or_admin" on public.comments
  for delete using (auth.uid() = author_id or public.is_admin());
