insert into public.categories (name, slug) values
  ('Elektronik', 'elektronik'),
  ('Dompet & Kartu', 'dompet-kartu'),
  ('Kunci & Aksesoris', 'kunci-aksesoris'),
  ('Tas & Dokumen', 'tas-dokumen')
on conflict (slug) do nothing;

insert into public.locations (name, area) values
  ('Gedung Utama', 'Kampus / Area Pusat'),
  ('Perpustakaan', 'Lantai 1-2'),
  ('Area Parkir', 'Gerbang Utara'),
  ('Kantin', 'Area Mahasiswa')
on conflict (name) do nothing;

-- Ganti UUID di bawah dengan UID asli dari Authentication -> Users
insert into public.profiles (id, full_name, role, phone) values
  ('UUID_ADMIN_DISINI', 'Admin LostLink', 'admin', '081200000001'),
  ('UUID_USER1_DISINI', 'User Demo 1', 'user', '081200000002')
on conflict (id) do nothing;
