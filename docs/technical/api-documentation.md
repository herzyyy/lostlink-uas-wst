# API Documentation – LostLink

Kontrak resmi seluruh endpoint API **LostLink** (`src/app/api/**`) sebagai acuan bersama tim Backend, Frontend, dan QA (**Issue #14**).

> **Acuan database:** `supabase/migrations/001_init_lostlink.sql`, `002_rls_and_storage.sql`, dan `003_matches_claims_profiles_rls.sql`.

---

## 1. Konvensi Umum

- **Base URL lokal:** `http://localhost:3000/api`
- **Base URL produksi:** `<URL-Vercel>/api`
- **Format data:** JSON (`Content-Type: application/json`), kecuali upload foto (`multipart/form-data`).
- **Autentikasi:** kirim access token Supabase Auth pada header:
  ```http
  Authorization: Bearer <access_token>
  ```
- **Format error standar:**
  ```json
  {
    "error": "Pesan error berbahasa Indonesia",
    "details": ["opsional: daftar error validasi"]
  }
  ```

### Kode Status HTTP
| Kode | Arti |
|---|---|
| `200` | Sukses (GET / PUT / PATCH / DELETE) |
| `201` | Berhasil dibuat (POST) |
| `400` | Input tidak valid / aturan bisnis tidak terpenuhi |
| `401` | Belum login / token tidak valid |
| `403` | Tidak punya hak akses (bukan pemilik / bukan admin) |
| `404` | Data tidak ditemukan |
| `409` | Konflik data (mis. email sudah terdaftar, klaim pending duplikat) |
| `500` | Kesalahan internal server |

---

## 2. Catatan Integrasi Penting Antar-Anggota

1. **Ahmad (Auth & Claims):**
   - Belum ada trigger otomatis dari `auth.users` ke `public.profiles`. Pada `POST /api/auth/register`, setelah `supabase.auth.signUp()` berhasil, **wajib langsung `insert` ke `public.profiles`** (`id`, `full_name`, `email`, `role: 'user'`, `phone`).
   - Cek `profiles.is_active === true` saat autentikasi; user nonaktif ditolak (`403`).
   - Gunakan `claims.proof_note` dan `claims.admin_note` (wajib terisi saat `approved`/`rejected`, aturan **R-09**).
2. **Desi (Comments & Notifications):**
   - Gunakan kolom `comments.author_id` dan `comments.body`.
   - Setiap `insert` ke `notifications` **wajib mengisi `title` dan `message`**.
3. **Adrian W. (Categories & Locations):**
   - `categories.id` dan `locations.id` bertipe **`uuid`**, bukan integer.
   - `categories` memiliki kolom `slug` (unik); `locations` memiliki kolom `area` (opsional).
4. **Andrian (Items, Photos, Matches, Status, Stats):**
   - Gunakan `items.reporter_id`, `items.incident_date`, dan status `'open' | 'matched' | 'claimed' | 'resolved' | 'archived'`.
   - Simpan `secret_detail` ke tabel terpisah `public.item_secrets`.
   - Simpan foto ke bucket `item-photos` dan catat `storage_path`, `public_url`, `sort_order` (`1..3`).

---

## 3. Aturan Bisnis (`R-01` s.d. `R-10`)

- **R-01:** Hanya user login (`is_active = true`) yang boleh membuat laporan, klaim, dan komentar.
- **R-02:** Hanya pembuat laporan (`reporter_id`) atau admin yang boleh mengubah/menghapus laporan.
- **R-03:** Laporan berstatus `claimed` atau `resolved` tidak boleh dihapus oleh user biasa.
- **R-04:** Klaim hanya untuk laporan bertipe `'found'` dan tidak boleh oleh pembuat laporan itu sendiri.
- **R-05:** Satu user hanya boleh punya 1 klaim `pending` per laporan (dijaga unique index `idx_claims_one_pending_per_user`).
- **R-06:** Laporan `'found'` menyimpan `secret_detail` di tabel `item_secrets` untuk verifikasi admin.
- **R-07:** `secret_detail` dan `contact_note` tidak pernah ditampilkan ke publik.
- **R-08:** Maksimal **3 foto** per laporan, maks. **2 MB** per file, format **JPG / PNG / WEBP**.
- **R-09:** Admin wajib mengisi `admin_note` saat menyetujui/menolak klaim.
- **R-10:** Hanya admin yang dapat mengubah status laporan menjadi `resolved` (atau `archived`).

---

## 4. Ringkasan Semua Endpoint

| Modul | Method | Endpoint | Akses | PJ |
|---|---|---|---|---|
| Auth | `POST` | `/api/auth/register` | Publik | Ahmad |
| Auth | `POST` | `/api/auth/login` | Publik | Ahmad |
| Auth | `POST` | `/api/auth/logout` | User | Ahmad |
| Auth | `GET` | `/api/auth/me` | User | Ahmad |
| Items | `GET` | `/api/items` | Publik | Andrian |
| Items | `GET` | `/api/items/:id` | Publik | Andrian |
| Items | `POST` | `/api/items` | User | Andrian |
| Items | `PUT` | `/api/items/:id` | Pemilik / Admin | Andrian |
| Items | `DELETE` | `/api/items/:id` | Pemilik / Admin | Andrian |
| Photos | `POST` | `/api/items/:id/photos` | Pemilik | Andrian |
| Matches | `GET` | `/api/items/:id/matches` | Pemilik / Admin | Andrian |
| Status | `PATCH` | `/api/items/:id/status` | Admin | Andrian |
| Stats | `GET` | `/api/stats` | User / Admin | Andrian |
| Claims | `POST` | `/api/claims` | User | Ahmad |
| Claims | `GET` | `/api/claims` | User / Admin | Ahmad |
| Claims | `PATCH` | `/api/claims/:id` | Admin | Ahmad |
| Admin Users | `GET` | `/api/admin/users` | Admin | Ahmad |
| Admin Users | `PATCH` | `/api/admin/users/:id` | Admin | Ahmad |
| Comments | `GET` | `/api/items/:id/comments` | Publik | Desi |
| Comments | `POST` | `/api/items/:id/comments` | User | Desi |
| Comments | `DELETE` | `/api/comments/:id` | Pemilik / Admin | Desi |
| Notifications | `GET` | `/api/notifications` | User | Desi |
| Notifications | `PATCH` | `/api/notifications/:id/read` | User | Desi |
| Categories | `GET` | `/api/categories` | Publik | Adrian W. |
| Categories | `POST / PUT / DELETE` | `/api/categories(/:id)` | Admin | Adrian W. |
| Locations | `GET` | `/api/locations` | Publik | Adrian W. |
| Locations | `POST / PUT / DELETE` | `/api/locations(/:id)` | Admin | Adrian W. |

---

## 5. Detail Endpoint per Modul

### 5.1 Autentikasi (PJ: Ahmad)

#### `POST /api/auth/register`
Request:
```json
{
  "full_name": "Budi Santoso",
  "email": "budi@example.com",
  "password": "Password123!",
  "phone": "081234567890"
}
```
Response `201`:
```json
{
  "user": { "id": "uuid", "full_name": "Budi Santoso", "email": "budi@example.com", "role": "user" }
}
```
*Wajib melakukan `insert` ke `public.profiles` setelah `signUp()` berhasil. Error `409` bila email sudah terdaftar.*

#### `POST /api/auth/login`
Request: `{ "email": "user1@lostlink.test", "password": "User123!" }`  
Response `200`:
```json
{
  "access_token": "jwt-token",
  "user": { "id": "uuid", "full_name": "User Demo 1", "email": "user1@lostlink.test", "role": "user" }
}
```

#### `POST /api/auth/logout` *(User)*
Response `200`: `{ "logged_out": true }`

#### `GET /api/auth/me` *(User)*
Response `200`: `{ "id": "uuid", "full_name": "...", "email": "...", "phone": "...", "role": "user", "avatar_url": null, "is_active": true }`

---

### 5.2 Laporan Barang, Foto, Matches, Status & Stats (PJ: Andrian)

#### `GET /api/items` *(Publik)*
Query params opsional:
- `q` (pencarian pada `title` dan `description`)
- `type` (`lost` | `found`)
- `category_id` (`uuid`)
- `location_id` (`uuid`)
- `status` (`open` | `matched` | `claimed` | `resolved` | `archived`)
- `date_from`, `date_to` (`YYYY-MM-DD`, filter `incident_date`)
- `page` (default `1`, 12 data per halaman)

Response `200` *(tanpa `contact_note` & `secret_detail`)*:
```json
{
  "data": [
    {
      "id": "uuid",
      "reporter_id": "uuid",
      "category_id": "uuid",
      "location_id": "uuid",
      "type": "lost",
      "title": "Dompet kulit coklat",
      "description": "Hilang di area parkir utara, berisi KTP",
      "incident_date": "2026-12-20",
      "status": "open",
      "categories": { "name": "Dompet & Kartu", "slug": "dompet-kartu" },
      "locations": { "name": "Area Parkir", "area": "Gerbang Utara" },
      "item_photos": [{ "id": "uuid", "public_url": "https://...", "sort_order": 1 }],
      "created_at": "2026-12-20T08:00:00Z",
      "updated_at": "2026-12-20T08:00:00Z"
    }
  ],
  "page": 1,
  "page_size": 12,
  "total": 1,
  "total_pages": 1
}
```

#### `GET /api/items/:id` *(Publik)*
Sama seperti satu objek di atas. Field `contact_note` dan `item_secrets.secret_detail` **hanya dikirim** jika user login adalah pemilik (`reporter_id`) atau `admin`.

#### `POST /api/items` *(User)*
Request:
```json
{
  "type": "found",
  "title": "Dompet kulit coklat ditemukan",
  "description": "Ditemukan di dekat meja baca perpustakaan lantai 2",
  "category_id": "uuid",
  "location_id": "uuid",
  "incident_date": "2026-12-20",
  "secret_detail": "Ada stiker kecil berwarna biru di bagian dalam",
  "contact_note": "Titip di pos satpam / WA 08xxxx"
}
```
Response `201`:
```json
{ "id": "uuid", "status": "matched", "matches_found": 1 }
```
*Bila `secret_detail` diisi, backend menyimpannya ke tabel `public.item_secrets`.*

#### `PUT /api/items/:id` *(Pemilik / Admin)*
Update sebagian field (`type` tidak boleh diubah; laporan berstatus `resolved` atau `archived` tidak boleh diubah). Menjalankan ulang pencocokan otomatis.  
Response `200`: `{ "id": "uuid", "updated": true, "matches_found": 0 }`

#### `DELETE /api/items/:id` *(Pemilik / Admin)*
User biasa tidak boleh menghapus laporan berstatus `claimed` atau `resolved` (`403`, aturan **R-03**). Menghapus file foto terkait di bucket `item-photos`.  
Response `200`: `{ "id": "uuid", "deleted": true }`

#### `POST /api/items/:id/photos` *(Pemilik)*
- Content-Type: `multipart/form-data`, field: `files` (1–3 file).
- Validasi: total foto laporan ≤ 3, ukuran ≤ 2 MB, tipe `image/jpeg`, `image/png`, `image/webp`.
Response `201`:
```json
{
  "photos": [
    { "id": "uuid", "storage_path": "<item_id>/<uuid>.jpg", "public_url": "https://...", "sort_order": 1 }
  ]
}
```

#### `GET /api/items/:id/matches` *(Pemilik / Admin)*
Response `200`:
```json
{
  "data": [
    {
      "match_id": "uuid",
      "score": 87,
      "item": { "id": "uuid", "type": "lost", "title": "...", "incident_date": "2026-12-20", "status": "matched" }
    }
  ]
}
```

#### `PATCH /api/items/:id/status` *(Admin)*
Request: `{ "status": "resolved" }` *(nilai yang diizinkan: `resolved` dari `claimed`, atau `archived`)*.  
Response `200`: `{ "id": "uuid", "status": "resolved" }`

#### `GET /api/stats` *(User / Admin)*
Response `200` (user biasa):
```json
{ "total_items": 12, "lost_items": 7, "found_items": 5, "returned_items": 3 }
```
*Admin menerima tambahan `pending_claims` dan `total_users`.* (`returned_items` = jumlah item berstatus `resolved`).

---

### 5.3 Klaim & Admin Users (PJ: Ahmad)

#### `POST /api/claims` *(User)*
- Hanya untuk item bertipe `found`, bukan milik sendiri (**R-04**), maks. 1 klaim `pending` per user per item (**R-05**).
Request:
```json
{
  "item_id": "uuid-barang-temuan",
  "lost_item_id": "uuid-opsional",
  "proof_note": "Di dalamnya ada stiker biru dan kartu pelajar atas nama Budi",
  "proof_photo_url": null
}
```
Response `201`: `{ "id": "uuid", "status": "pending" }` *(mengubah status item menjadi `claimed` dan mengirim notifikasi ke admin + pemilik laporan temuan)*.

#### `GET /api/claims` *(User: milik sendiri / Admin: semua klaim)*
Query opsional: `status` (`pending` | `approved` | `rejected`).

#### `PATCH /api/claims/:id` *(Admin)*
- `admin_note` **wajib diisi** (**R-09**).
Request:
```json
{ "status": "approved", "admin_note": "Ciri sesuai dengan secret_detail, silakan ambil di pos satpam." }
```
Response `200`: `{ "id": "uuid", "status": "approved", "reviewed_at": "2026-12-21T10:00:00Z" }`
*(Jika `rejected` dan tidak ada klaim pending lain, status item kembali ke `matched` jika ada baris di `matches`, atau `open`. Notifikasi dikirim ke pengaju klaim.)*

#### `GET /api/admin/users` *(Admin)*
Menampilkan daftar `profiles` (`id`, `full_name`, `email`, `phone`, `role`, `is_active`, `created_at`).

#### `PATCH /api/admin/users/:id` *(Admin)*
Request: `{ "role": "admin" }` atau `{ "is_active": false }`.

---

### 5.4 Komentar & Notifikasi (PJ: Desi)

#### `GET /api/items/:id/comments` *(Publik)*
Mengembalikan daftar komentar diurutkan `created_at` naik (`id`, `item_id`, `author_id`, `body`, `created_at`, plus nama penulis dari `profiles.full_name`).

#### `POST /api/items/:id/comments` *(User)*
Request: `{ "body": "Apakah dompetnya masih ada?" }`  
Response `201`: objek komentar baru *(mengirim notifikasi ke `items.reporter_id` jika pengomentar bukan pemilik laporan)*.

#### `DELETE /api/comments/:id` *(Pemilik / Admin)*
Response `200`: `{ "id": "uuid", "deleted": true }`

#### `GET /api/notifications` *(User)*
Mengembalikan notifikasi milik user login (`id`, `title`, `message`, `link`, `is_read`, `created_at`) diurutkan terbaru.

#### `PATCH /api/notifications/:id/read` *(User)*
Response `200`: `{ "id": "uuid", "is_read": true }`

---

### 5.5 Master Data Kategori & Lokasi (PJ: Adrian W.)

#### Categories (`/api/categories` & `/api/categories/:id`)
- `GET /api/categories` *(Publik)* → daftar `{ id (uuid), name, slug, created_at }`
- `POST /api/categories` *(Admin)* → `{ "name": "Elektronik", "slug": "elektronik" }`
- `PUT /api/categories/:id` *(Admin)* → ubah `name` / `slug`
- `DELETE /api/categories/:id` *(Admin)* → hapus kategori

#### Locations (`/api/locations` & `/api/locations/:id`)
- `GET /api/locations` *(Publik)* → daftar `{ id (uuid), name, area, created_at }`
- `POST /api/locations` *(Admin)* → `{ "name": "Perpustakaan", "area": "Lantai 1-2" }`
- `PUT /api/locations/:id` *(Admin)* → ubah `name` / `area`
- `DELETE /api/locations/:id` *(Admin)* → hapus lokasi

*(Catatan: bila kategori/lokasi sudah dipakai oleh laporan, `items.category_id` / `items.location_id` akan otomatis menjadi `NULL` sesuai constraint `on delete set null`, atau API dapat menolak hapus dengan `409` bila aturan bisnis menghendaki perlindungan data.)*
