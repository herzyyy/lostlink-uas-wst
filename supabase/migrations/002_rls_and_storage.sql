-- 002: RLS seluruh tabel (termasuk DELETE), helper is_admin(), dan bucket item-photos
alter table public.profiles enable row level security;
alter table public.categories enable row level security;
alter table public.locations enable row level security;
alter table public.items enable row level security;
alter table public.item_secrets enable row level security;
alter table public.item_photos enable row level security;
alter table public.claims enable row level security;
alter table public.comments enable row level security;
alter table public.notifications enable row level security;
alter table public.matches enable row level security;

create or replace function public.is_admin()
returns boolean
language sql
stable
as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and role = 'admin' and is_active = true
  );
$$;

drop policy if exists "profiles_select_own_or_admin" on public.profiles;
create policy "profiles_select_own_or_admin" on public.profiles
  for select using (auth.uid() = id or public.is_admin());

drop policy if exists "profiles_update_own_or_admin" on public.profiles;
create policy "profiles_update_own_or_admin" on public.profiles
  for update using (auth.uid() = id or public.is_admin());

drop policy if exists "categories_public_read" on public.categories;
create policy "categories_public_read" on public.categories
  for select using (true);

drop policy if exists "categories_admin_write" on public.categories;
create policy "categories_admin_write" on public.categories
  for all using (public.is_admin()) with check (public.is_admin());

drop policy if exists "locations_public_read" on public.locations;
create policy "locations_public_read" on public.locations
  for select using (true);

drop policy if exists "locations_admin_write" on public.locations;
create policy "locations_admin_write" on public.locations
  for all using (public.is_admin()) with check (public.is_admin());

drop policy if exists "items_public_read" on public.items;
create policy "items_public_read" on public.items
  for select using (true);

drop policy if exists "items_insert_auth" on public.items;
create policy "items_insert_auth" on public.items
  for insert with check (auth.uid() = reporter_id);

drop policy if exists "items_update_owner_or_admin" on public.items;
create policy "items_update_owner_or_admin" on public.items
  for update using (auth.uid() = reporter_id or public.is_admin());

drop policy if exists "items_delete_owner_or_admin" on public.items;
create policy "items_delete_owner_or_admin" on public.items
  for delete using (auth.uid() = reporter_id or public.is_admin());

drop policy if exists "item_secrets_owner_or_admin" on public.item_secrets;
create policy "item_secrets_owner_or_admin" on public.item_secrets
  for all using (
    public.is_admin() or exists (
      select 1 from public.items i where i.id = item_id and i.reporter_id = auth.uid()
    )
  );

drop policy if exists "item_photos_public_read" on public.item_photos;
create policy "item_photos_public_read" on public.item_photos
  for select using (true);

drop policy if exists "item_photos_owner_insert" on public.item_photos;
create policy "item_photos_owner_insert" on public.item_photos
  for insert with check (
    exists (select 1 from public.items i where i.id = item_id and i.reporter_id = auth.uid())
    or public.is_admin()
  );

drop policy if exists "item_photos_delete_owner_or_admin" on public.item_photos;
create policy "item_photos_delete_owner_or_admin" on public.item_photos
  for delete using (
    public.is_admin()
    or exists (
      select 1 from public.items i where i.id = item_id and i.reporter_id = auth.uid()
    )
  );

drop policy if exists "claims_select_involved_or_admin" on public.claims;
create policy "claims_select_involved_or_admin" on public.claims
  for select using (
    auth.uid() = claimant_id
    or public.is_admin()
    or exists (select 1 from public.items i where i.id = item_id and i.reporter_id = auth.uid())
  );

drop policy if exists "claims_insert_auth" on public.claims;
create policy "claims_insert_auth" on public.claims
  for insert with check (auth.uid() = claimant_id);

drop policy if exists "claims_update_admin_or_owner" on public.claims;
create policy "claims_update_admin_or_owner" on public.claims
  for update using (
    public.is_admin()
    or exists (select 1 from public.items i where i.id = item_id and i.reporter_id = auth.uid())
  );

drop policy if exists "comments_public_read" on public.comments;
create policy "comments_public_read" on public.comments
  for select using (true);

drop policy if exists "comments_insert_auth" on public.comments;
create policy "comments_insert_auth" on public.comments
  for insert with check (auth.uid() = author_id);

drop policy if exists "comments_delete_owner_or_admin" on public.comments;
create policy "comments_delete_owner_or_admin" on public.comments
  for delete using (auth.uid() = author_id or public.is_admin());

drop policy if exists "notifications_own_read" on public.notifications;
create policy "notifications_own_read" on public.notifications
  for select using (auth.uid() = user_id or public.is_admin());

drop policy if exists "notifications_own_update" on public.notifications;
create policy "notifications_own_update" on public.notifications
  for update using (auth.uid() = user_id or public.is_admin());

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

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'item-photos',
  'item-photos',
  true,
  2097152,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do nothing;

drop policy if exists "item_photos_storage_read" on storage.objects;
create policy "item_photos_storage_read" on storage.objects
  for select using (bucket_id = 'item-photos');

drop policy if exists "item_photos_storage_upload" on storage.objects;
create policy "item_photos_storage_upload" on storage.objects
  for insert with check (bucket_id = 'item-photos' and auth.role() = 'authenticated');
