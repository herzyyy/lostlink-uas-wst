# Dokumentasi Keamanan (Security) – LostLink

Dokumen ini menjelaskan arsitektur keamanan, kontrol akses, perlindungan data sensitif, keamanan penyimpanan file, serta praktik keamanan repositori pada aplikasi **LostLink** (**Issue #15**).

> **Acuan implementasi nyata di repo:**
> - `src/lib/auth.ts`
> - `src/proxy.ts`
> - `src/app/api/auth/{register,login,logout,me}/route.ts`
> - `supabase/migrations/001_init_lostlink.sql`
> - `supabase/migrations/002_rls_and_storage.sql`
> - `supabase/migrations/003_matches_claims_profiles_rls.sql`
> - `.gitignore` dan `.env.example`

---

## 1. Arsitektur Autentikasi

LostLink menggunakan **Supabase Auth** (`auth.users`) yang dipadukan dengan tabel profil aplikasi **`public.profiles`** untuk menyimpan peran (`role`) dan status aktif (`is_active`).

- **Mekanisme pengiriman token:** setiap endpoint yang memerlukan autentikasi membaca access token JWT dari header HTTP:
  ```http
  Authorization: Bearer <access_token>
  ```
- **Client Supabase stateless:** seluruh client server-side di `src/lib/auth.ts` dibuat menggunakan opsi `STATELESS_AUTH_OPTIONS`:
  ```ts
  {
    autoRefreshToken: false,
    persistSession: false,
    detectSessionInUrl: false,
  }
  ```
  Pendekatan ini memastikan tidak ada sesi pengguna yang tersimpan di memori server lintas request.
- **Inisialisasi lazy:** client dibuat saat fungsi dipanggil (bukan di level top-level modul) sehingga proses `next build` tetap berjalan aman walaupun variabel `.env.local` belum tersedia saat kompilasi.
- **Verifikasi server-side:** token selalu diverifikasi langsung ke Supabase Auth melalui `supabaseAdmin.auth.getUser(token)`, tidak sekadar di-decode di backend.
- **Pencabutan sesi saat logout:** `POST /api/auth/logout` memanggil `supabaseAdmin.auth.admin.signOut(auth.token, "local")` sehingga hanya sesi aktif milik token tersebut yang diakhiri tanpa memaksa logout perangkat lain.

---

## 2. Alur Kerja `src/lib/auth.ts`

File `src/lib/auth.ts` dirancang mandiri (tidak bergantung pada file milik anggota lain) agar dapat dipakai ulang oleh seluruh Route Handler backend.

### 2.1 Fungsi yang Diekspor

| Fungsi | Kegunaan | Perilaku Keamanan |
|---|---|---|
| `getSupabaseAnonClient()` | Client anon (`NEXT_PUBLIC_SUPABASE_ANON_KEY`) | Dipakai untuk operasi auth publik: `signUp()` dan `signInWithPassword()`. |
| `getSupabaseAdminClient()` | Client service-role (`SUPABASE_SERVICE_ROLE_KEY`) | **Khusus server/API routes.** Dipakai untuk verifikasi token, membaca/menulis `public.profiles`, rollback `auth.users`, dan `admin.signOut()`. |
| `extractBearerToken(req)` | Membaca header `Authorization` | Mencocokkan pola `/^Bearer\s+(\S+)$/i` (case-insensitive) dan mengembalikan token atau `null`. |
| `getAuthUser(req)` | Autentikasi opsional (untuk endpoint publik dengan data tambahan) | Mengembalikan `AuthUser` hanya jika token valid, profil ada, dan `is_active === true`; selain itu mengembalikan `null`. Cocok untuk `GET /api/items/:id`. |
| `requireAuth(req)` | Autentikasi wajib | Mengembalikan `401` jika token kosong/tidak valid/profil tidak ada, `403` jika `profiles.is_active === false`, dan `500` jika konfigurasi/query server gagal. |
| `requireAdmin(req)` | Otorisasi khusus admin | Memanggil `requireAuth(req)`, lalu menolak `role !== 'admin'` dengan HTTP `403`. |
| `errorResponse(status, error, details?)` | Format error standar | Menghasilkan JSON `{ "error": "...", "details": [...] }` (`details` hanya disertakan jika ada). |

### 2.2 Sinkronisasi Manual `auth.users` → `public.profiles` Saat Registrasi

Karena database LostLink **belum menggunakan trigger otomatis** dari `auth.users` ke `public.profiles`, endpoint `POST /api/auth/register` menjalankan alur sinkronisasi aman secara eksplisit:

1. **Validasi input:** memeriksa `full_name` (minimal 2 karakter), format `email` (di-normalisasi dengan `trim().toLowerCase()`), `password` (minimal 8 karakter), dan `phone` opsional (harus berupa teks; string kosong disimpan sebagai `null`).
2. **Pencegahan duplikasi awal:** memeriksa `public.profiles` berdasarkan `email` memakai `supabaseAdmin`. Jika sudah ada, langsung menolak dengan HTTP **`409`**.
3. **Pembuatan akun di Supabase Auth:** memanggil `supabaseAnon.auth.signUp()` dengan metadata `full_name`.
4. **Penanganan error duplikat:** kode `user_already_exists` / `email_exists` atau pesan duplikat dari Supabase dipetakan menjadi HTTP **`409`**.
5. **Proteksi enumerasi email (`identities`):** saat fitur konfirmasi email Supabase aktif, Supabase mengembalikan objek user semu dengan `identities: []` untuk email yang sudah terdaftar. Backend secara eksplisit memeriksa kondisi ini dan mengembalikan HTTP **`409`** agar tidak terjadi insert profil menggantung atau kebocoran status akun yang tidak konsisten.
6. **Insert ke `public.profiles`:** menyimpan `id`, `full_name`, `email`, `phone`, serta memaksa **`role: 'user'`** dan **`is_active: true`** dari server (nilai `role` dari body request tidak pernah dipercaya untuk mencegah *privilege escalation*).
7. **Rollback / cleanup bila gagal:** apabila `insert` ke `public.profiles` gagal, backend langsung memanggil `supabaseAdmin.auth.admin.deleteUser(createdUser.id)` di dalam blok `try/catch` agar tidak ada akun yatim di `auth.users`. Jika gagal akibat Postgres unique violation (`23505`), dikembalikan HTTP **`409`**; selain itu HTTP **`500`**.

---

## 3. Pengecekan Status Akun Aktif (`profiles.is_active`)

Seluruh jalur autentikasi memverifikasi kolom `profiles.is_active === true`:

- **`POST /api/auth/login`:** setelah password terverifikasi oleh Supabase Auth, backend memeriksa `public.profiles`. Bila `is_active === false`, login ditolak dengan HTTP **`403`** (`"Akun Anda sedang dinonaktifkan. Silakan hubungi admin."`) dan `access_token` tidak dikirim ke klien.
- **`requireAuth(req)` & `requireAdmin(req)`:** bila akun dinonaktifkan oleh admin saat token lama masih berlaku, setiap akses berikutnya ke endpoint terproteksi (termasuk `/api/auth/me` dan `/api/auth/logout`) langsung ditolak dengan HTTP **`403`**.
- **`getAuthUser(req)`:** akun nonaktif diperlakukan sebagai tidak terautentikasi (`null`), sehingga tidak pernah memperoleh data privat pemilik maupun admin.

---

## 4. Proteksi Boundary Admin (Next.js 16 `src/proxy.ts`)

Sesuai konvensi **Next.js 16** (`node_modules/next/dist/docs/app/api-reference/file-conventions/proxy.md`), file `middleware.ts` telah diganti menjadi **`src/proxy.ts`** yang berjalan pada Node.js runtime secara default.

- **Cakupan matcher:**
  ```ts
  export const config = {
    matcher: ["/api/admin/:path*"],
  };
  ```
- **Fungsi boundary:** `proxy(request)` memanggil `requireAdmin(request)` untuk memastikan setiap request ke `/api/admin/*` memiliki token valid (`401`), akun aktif (`403`), dan `role === 'admin'` (`403`) sebelum mencapai Route Handler.
- **Pertahanan berlapis (*defense in depth*):** sesuai rekomendasi resmi Next.js 16, `src/proxy.ts` **bukan pengganti** pemeriksaan otorisasi di dalam handler. Setiap Route Handler admin **wajib tetap memanggil `requireAdmin(req)`**, terutama untuk endpoint admin yang berada **di luar** prefix `/api/admin/*`, seperti:
  - `PATCH /api/claims/:id` (verifikasi klaim oleh admin)
  - `PATCH /api/items/:id/status` (ubah status menjadi `resolved` atau `archived`)
  - `POST` / `PUT` / `DELETE` pada `/api/categories(/:id)` dan `/api/locations(/:id)`
  - Endpoint `GET` / `PATCH` pada `/api/admin/users(/:id)`
  - `DELETE /api/comments/:id` dan `PUT`/`DELETE /api/items/:id` (memeriksa kepemilikan **atau** `role === 'admin'`)

> **Catatan frontend:** Halaman UI `/admin` tidak dimasukkan ke matcher `proxy.ts` karena navigasi browser tidak otomatis mengirim header `Authorization: Bearer`. Jika ke depannya tim beralih memakai cookie sesi, matcher dapat diperluas secara terencana.

---

## 5. Pemisahan Environment Variable & API Key

| Variabel | Format Umum | Ruang Eksekusi | Aturan Keamanan |
|---|---|---|---|
| `NEXT_PUBLIC_SUPABASE_URL` | `https://<project-ref>.supabase.co` | Client & Server | Identitas endpoint proyek Supabase (non-rahasia). |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | `sb_publishable_...` | Client & Server | Aman terekspos ke browser **selama RLS aktif** pada seluruh tabel. |
| `SUPABASE_SERVICE_ROLE_KEY` | `sb_secret_...` | **Server-only** | **Sangat rahasia** dan melewati (*bypass*) RLS. Dilarang diberi awalan `NEXT_PUBLIC_`, dilarang diimpor ke komponen client (`"use client"`), dan dilarang ditulis di dokumentasi atau repositori. |
| `NEXT_PUBLIC_SITE_URL` | `http://localhost:3000` / URL Vercel | Client & Server | Alamat dasar situs untuk tautan aplikasi. |

---

## 6. Perlindungan Data Sensitif

1. **Pemisahan `secret_detail` ke tabel `public.item_secrets` (Aturan `R-06` & `R-07`):**
   - Ciri khusus barang temuan (`secret_detail`) **tidak disimpan** di tabel `public.items`, melainkan di tabel terpisah `public.item_secrets` (`item_id` sebagai primary key sekaligus foreign key ke `items.id` dengan `on delete cascade`).
   - Policy RLS `item_secrets_owner_or_admin` memastikan hanya **pembuat laporan (`items.reporter_id`)** dan **admin (`public.is_admin()`)** yang dapat membaca atau memodifikasinya.
2. **Penyembunyian `contact_note` dari publik (Aturan `R-07`):**
   - Endpoint publik `GET /api/items` tidak boleh mengembalikan kolom `contact_note` maupun data `item_secrets`.
   - Endpoint `GET /api/items/:id` hanya boleh menyertakan `contact_note` dan `item_secrets.secret_detail` apabila pemanggil adalah pemilik laporan (`user.id === item.reporter_id`) atau `admin`.
3. **Minimalisasi data error:**
   - Detail internal error Supabase/PostgreSQL hanya dicatat di log server (`console.error`), sedangkan respons HTTP mengembalikan pesan umum berbahasa Indonesia.

---

## 7. Row Level Security (RLS) pada 10 Tabel PostgreSQL

Seluruh **10 tabel** dalam skema `public` mengaktifkan RLS (`alter table ... enable row level security;` pada `002_rls_and_storage.sql` dan `003_matches_claims_profiles_rls.sql`).

### 7.1 Fungsi Bantu `public.is_admin()`

```sql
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
```

Fungsi ini memastikan bahwa akun admin yang telah dinonaktifkan (`is_active = false`) otomatis kehilangan hak akses admin di level database maupun API.

### 7.2 Ringkasan Policy RLS per Tabel

| No | Tabel | Policy Utama | Ringkasan Hak Akses |
|---|---|---|---|
| 1 | `public.profiles` | `profiles_select_own_or_admin`, `profiles_update_own_or_admin` | User hanya membaca/mengubah profil sendiri (`auth.uid() = id`); admin boleh semua. |
| 2 | `public.categories` | `categories_public_read`, `categories_admin_write` | Baca publik; tambah/ubah/hapus hanya admin. |
| 3 | `public.locations` | `locations_public_read`, `locations_admin_write` | Baca publik; tambah/ubah/hapus hanya admin. |
| 4 | `public.items` | `items_public_read`, `items_insert_auth`, `items_update_owner_or_admin`, `items_delete_owner_or_admin` | Baca publik; insert oleh user login (`reporter_id = auth.uid()`); update/delete oleh pemilik atau admin. |
| 5 | `public.item_secrets` | `item_secrets_owner_or_admin` | Seluruh operasi hanya untuk pemilik laporan terkait atau admin. |
| 6 | `public.item_photos` | `item_photos_public_read`, `item_photos_owner_insert`, `item_photos_delete_owner_or_admin` | Baca publik; insert/delete hanya pemilik laporan atau admin. |
| 7 | `public.claims` | `claims_select_involved_or_admin`, `claims_insert_auth`, `claims_update_admin_or_owner` | Select untuk pengaju, pemilik laporan, atau admin; insert oleh pengaju (`claimant_id = auth.uid()`); update oleh admin atau pemilik laporan. |
| 8 | `public.comments` | `comments_public_read`, `comments_insert_auth`, `comments_delete_owner_or_admin` | Baca publik; insert oleh penulis login (`author_id = auth.uid()`); delete oleh penulis atau admin. |
| 9 | `public.notifications` | `notifications_own_read`, `notifications_own_update` | Hanya penerima (`user_id = auth.uid()`) atau admin yang dapat membaca dan memperbarui status baca. |
| 10 | `public.matches` | `matches_select_involved_or_admin` | Hanya admin atau pemilik salah satu laporan yang cocok (`lost_item_id` / `found_item_id`). |

### 7.3 Integritas Data & Pencegahan Klaim Ganda

- Unique partial index **`idx_claims_one_pending_per_user`** pada `public.claims(item_id, claimant_id) where status = 'pending'` menjamin secara atomik di level database bahwa satu pengguna hanya dapat memiliki maksimal **1 klaim berstatus `pending`** untuk setiap laporan (**Aturan `R-05`**).
- Constraint `unique (lost_item_id, found_item_id)` dan `check (lost_item_id <> found_item_id)` pada `public.matches` mencegah pasangan duplikat atau pencocokan laporan dengan dirinya sendiri.
- **Catatan mengenai `GRANT` pada schema `public`:** hak akses `GRANT` bawaan Supabase pada schema `public` untuk role `anon` dan `authenticated` **tetap aman** karena setiap query melalui anon/user key selalu dievaluasi terhadap policy RLS aktif di seluruh 10 tabel di atas. Sementara itu, operasi yang menggunakan `SUPABASE_SERVICE_ROLE_KEY` melewati RLS sehingga backend **wajib** selalu menerapkan pemeriksaan autentikasi, status aktif, kepemilikan, dan peran secara eksplisit.

---

## 8. Keamanan Upload File (Supabase Storage)

Bucket **`item-photos`** dikonfigurasi ganda di database (`002_rls_and_storage.sql`) dan wajib divalidasi ulang di endpoint API `POST /api/items/:id/photos` (**Aturan `R-08`**):

| Parameter | Nilai Batasan |
|---|---|
| Nama bucket | `item-photos` (`public: true` untuk URL tampilan foto) |
| Maksimal jumlah foto | **3 foto per laporan** (dijaga `check (sort_order between 1 and 3)` di `public.item_photos`) |
| Ukuran maksimal per file | **2 MB** (`file_size_limit = 2097152` bytes) |
| Tipe MIME yang diizinkan | `image/jpeg`, `image/png`, `image/webp` |
| Policy baca (`storage.objects`) | `item_photos_storage_read` — publik untuk `bucket_id = 'item-photos'` |
| Policy unggah (`storage.objects`) | `item_photos_storage_upload` — hanya `auth.role() = 'authenticated'` pada `bucket_id = 'item-photos'` |

---

## 9. Praktik Keamanan Repositori & Operasional

1. **Pengabaian file rahasia di `.gitignore`:**
   - Baris `.env*` memblokir seluruh file environment (termasuk `.env.local`) agar tidak pernah ikut ter-commit.
   - Baris `!.env.example` mengizinkan template kosong `.env.example` tetap dilacak Git sebagai acuan nama variabel.
2. **Alur branch & tinjauan kode (PR):**
   - Dilarang melakukan push langsung ke branch `main` atau `develop`.
   - Setiap perubahan wajib masuk lewat branch pribadi dan Pull Request dengan minimal **1 approval reviewer** sebelum di-merge ke `develop`.
3. **Larangan pencatatan kredensial:**
   - Dilarang menulis API key asli, password akun demo, maupun isi `.env.local` ke dalam kode sumber, pesan commit, Issue, PR, dokumentasi Markdown, maupun grup publik.
4. **Rotasi kunci rahasia (*key rotation*):**
   - Apabila `SUPABASE_SERVICE_ROLE_KEY` atau kredensial lain terlanjur terekspos (mis. ter-commit ke Git, dikirim di grup publik, atau dibagikan di layanan eksternal), penanggung jawab proyek (Agung) wajib segera melakukan **rotate / regenerate** key tersebut di dashboard Supabase dan memperbarui variabel environment di Vercel serta `.env.local` seluruh anggota tim.

---

## 10. Ringkasan Kode Error Keamanan

| Kode HTTP | Arti Keamanan | Contoh Kasus di LostLink |
|---|---|---|
| `400` | Input tidak valid | JSON rusak, email tidak valid, password < 8 karakter, field wajib kosong. |
| `401` | Belum terautentikasi | Header `Authorization` tidak ada, token salah/kedaluwarsa/sudah logout, email/password login salah, profil tidak ditemukan. |
| `403` | Tidak punya hak akses | Akun nonaktif (`profiles.is_active === false`), email belum dikonfirmasi saat login, user biasa mengakses endpoint admin, atau bukan pemilik laporan. |
| `409` | Konflik data | Registrasi dengan email yang sudah terdaftar (baik terdeteksi di `profiles`, error Auth, `identities: []`, atau `23505`), klaim `pending` duplikat. |
| `500` | Kesalahan internal server | Konfigurasi environment variable belum lengkap atau kegagalan koneksi/query server tanpa membocorkan detail rahasia. |

> **Catatan operasional pengujian:** Apabila opsi *Confirm email* pada Supabase Auth masih aktif, pendaftaran berulang dapat terkena batas SMTP gratis (`email rate limit exceeded`). Untuk lingkungan development/demo tim, disarankan menonaktifkan *Confirm email* di dashboard Supabase agar pengujian `POST /api/auth/register` dapat langsung dilanjutkan tanpa kendala limit email.

---

## 11. Checklist Uji Keamanan Dasar

- [ ] `POST /api/auth/register` menolak `role: "admin"` dari body dan tetap membuat profil dengan `role: "user"`.
- [ ] `POST /api/auth/register` dengan email duplikat mengembalikan **`409 Conflict`**.
- [ ] `POST /api/auth/login` dengan password salah mengembalikan **`401 Unauthorized`**.
- [ ] `POST /api/auth/login` dengan akun yang memiliki `is_active = false` mengembalikan **`403 Forbidden`**.
- [ ] `GET /api/auth/me` tanpa header `Authorization` mengembalikan **`401 Unauthorized`**.
- [ ] `GET /api/auth/me` dengan token yang sudah di-logout (`POST /api/auth/logout`) mengembalikan **`401 Unauthorized`**.
- [ ] Token user biasa (`role: "user"`) ditolak **`403 Forbidden`** saat memanggil endpoint `/api/admin/*` (dijaga `src/proxy.ts` dan `requireAdmin`).
- [ ] `GET /api/items` dan `GET /api/items/:id` publik tidak menampilkan `contact_note` maupun `item_secrets.secret_detail`.
- [ ] Upload file selain JPG/PNG/WEBP, berukuran > 2 MB, atau melebihi 3 foto per laporan ditolak.
- [ ] `git status` dan riwayat commit bersih dari `.env.local` serta tidak ada secret key asli pada kode maupun dokumentasi.
