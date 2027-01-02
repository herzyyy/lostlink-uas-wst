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

-- UID asli akun demo dari Supabase Authentication -> Users (tanpa password)
insert into public.profiles (id, full_name, email, role, phone) values
  ('1897b74a-04be-458d-aff5-3572b82d3126', 'Admin LostLink', 'admin@lostlink.test', 'admin', '081200000001'),
  ('f3bfaa12-16c0-4872-9ef7-edb368bffc00', 'User Demo 1', 'user1@lostlink.test', 'user', '081200000002'),
  ('796f51b6-8b92-4055-9917-e80281899e8a', 'User Demo 2', 'user2@lostlink.test', 'user', '081200000003')
on conflict (id) do nothing;
