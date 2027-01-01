alter table public.profiles enable row level security;
alter table public.categories enable row level security;
alter table public.locations enable row level security;
alter table public.items enable row level security;
alter table public.item_secrets enable row level security;
alter table public.item_photos enable row level security;
alter table public.claims enable row level security;
alter table public.comments enable row level security;
alter table public.notifications enable row level security;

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

create policy "profiles_select_own_or_admin" on public.profiles
  for select using (auth.uid() = id or public.is_admin());
create policy "profiles_update_own_or_admin" on public.profiles
  for update using (auth.uid() = id or public.is_admin());

create policy "categories_public_read" on public.categories
  for select using (true);
create policy "categories_admin_write" on public.categories
  for all using (public.is_admin()) with check (public.is_admin());

create policy "locations_public_read" on public.locations
  for select using (true);
create policy "locations_admin_write" on public.locations
  for all using (public.is_admin()) with check (public.is_admin());

create policy "items_public_read" on public.items
  for select using (true);
create policy "items_insert_auth" on public.items
  for insert with check (auth.uid() = reporter_id);
create policy "items_update_owner_or_admin" on public.items
  for update using (auth.uid() = reporter_id or public.is_admin());

create policy "item_secrets_owner_or_admin" on public.item_secrets
  for all using (
    public.is_admin() or exists (
      select 1 from public.items i where i.id = item_id and i.reporter_id = auth.uid()
    )
  );

create policy "item_photos_public_read" on public.item_photos
  for select using (true);
create policy "item_photos_owner_insert" on public.item_photos
  for insert with check (
    exists (select 1 from public.items i where i.id = item_id and i.reporter_id = auth.uid())
    or public.is_admin()
  );

create policy "claims_select_involved_or_admin" on public.claims
  for select using (
    auth.uid() = claimant_id
    or public.is_admin()
    or exists (select 1 from public.items i where i.id = item_id and i.reporter_id = auth.uid())
  );
create policy "claims_insert_auth" on public.claims
  for insert with check (auth.uid() = claimant_id);
create policy "claims_update_admin_or_owner" on public.claims
  for update using (
    public.is_admin()
    or exists (select 1 from public.items i where i.id = item_id and i.reporter_id = auth.uid())
  );

create policy "comments_public_read" on public.comments
  for select using (true);
create policy "comments_insert_auth" on public.comments
  for insert with check (auth.uid() = author_id);

create policy "notifications_own_read" on public.notifications
  for select using (auth.uid() = user_id or public.is_admin());
create policy "notifications_own_update" on public.notifications
  for update using (auth.uid() = user_id or public.is_admin());

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'item-photos',
  'item-photos',
  true,
  2097152,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do nothing;

create policy "item_photos_storage_read" on storage.objects
  for select using (bucket_id = 'item-photos');

create policy "item_photos_storage_upload" on storage.objects
  for insert with check (bucket_id = 'item-photos' and auth.role() = 'authenticated');
