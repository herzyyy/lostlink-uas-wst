# System Architecture – LostLink

Dokumen ini menjelaskan arsitektur sistem **LostLink** (Platform Barang Hilang & Ditemukan Berbasis Web) sebagai acuan resmi Kelompok 2 untuk pengembangan, pengujian, dan dokumentasi proyek (**Issue #14**).

> **Acuan skema database:** `supabase/migrations/001_init_lostlink.sql`, `002_rls_and_storage.sql`, dan `003_matches_claims_profiles_rls.sql`.

---

## 1. Gambaran Umum Arsitektur

LostLink menggunakan arsitektur **full-stack monolithic berbasis Next.js** yang terhubung ke **Supabase** (BaaS: PostgreSQL, Auth, dan Object Storage) dan di-deploy otomatis melalui **Vercel** dari repository GitHub.

Seluruh frontend dan backend memakai **TypeScript**, sehingga tim tidak perlu memelihara dua server terpisah.

```mermaid
flowchart LR
  subgraph Client["Pengguna (Browser / Mobile)"]
    U["Pengunjung / User / Admin"]
  end

  subgraph App["Next.js App Router (Vercel)"]
    FE["Frontend UI (React + Tailwind CSS)"]
    API["Backend API Routes (src/app/api)"]
    LIB["Business Logic (auth, matching, validation)"]
  end

  subgraph Supa["Supabase (Backend Services)"]
    AUTH["Supabase Auth (auth.users)"]
    DB[("PostgreSQL + RLS (10 tabel)")]
    ST["Supabase Storage (bucket: item-photos)"]
  end

  subgraph DevOps["Alur Kolaborasi & Deploy"]
    GH["GitHub (main / develop / PR)"]
    VC["Vercel (CI/CD Auto-Deploy)"]
  end

  U --> FE
  FE --> API
  API --> LIB
  LIB --> AUTH
  LIB --> DB
  LIB --> ST
  GH --> VC
  VC --> App
```

---

## 2. Pembagian Lapisan Sistem

| Lapisan | Teknologi | Lokasi di Repo | Tanggung Jawab |
|---|---|---|---|
| **Presentation (Frontend)** | Next.js App Router, React, Tailwind CSS | `src/app/`, `src/components/` | Halaman publik, form laporan, filter, detail, dashboard, panel admin, profil, notifikasi, FAQ |
| **Application (Backend API)** | Next.js Route Handlers (TypeScript) | `src/app/api/**` | Validasi input, verifikasi token & role, aturan bisnis (`R-01` s.d. `R-10`), response JSON |
| **Domain / Helpers** | TypeScript | `src/lib/` | Koneksi Supabase, helper auth/role, rumus skor pencocokan, helper notifikasi, validasi |
| **Data & Security** | Supabase PostgreSQL + RLS | `supabase/migrations/`, `supabase/seed.sql` | 10 tabel relasional, foreign key, index, unique constraint, Row Level Security |
| **Authentication** | Supabase Auth | `auth.users` + `public.profiles` | Manajemen sesi & password terenkripsi, role (`user` / `admin`), status `is_active` |
| **File Storage** | Supabase Storage | Bucket `item-photos` | Menyimpan foto barang (maks. 3 foto/laporan, 2 MB/foto, JPG/PNG/WEBP) |
| **Deployment & CI/CD** | GitHub + Vercel | Branch `main` | Build & deploy otomatis saat branch rilis `main` diperbarui |

### Kenapa Supabase (bukan Firebase)?
Data LostLink bersifat **relasional** (laporan ↔ kategori/lokasi ↔ foto ↔ pencocokan ↔ klaim ↔ komentar ↔ notifikasi), sehingga **PostgreSQL** jauh lebih cocok dan langsung mendukung pembuatan ERD formal. Selain itu, Supabase sudah menyatukan database, auth, dan storage dalam satu paket gratis tanpa perlu layanan tambahan seperti Firebase atau WhatsApp API.

---

## 3. Arsitektur Keamanan & Privasi

1. **Pemisahan kunci API (Next.js convention):**
   - `NEXT_PUBLIC_SUPABASE_URL` & `NEXT_PUBLIC_SUPABASE_ANON_KEY` (`sb_publishable_...`) aman dipakai di browser karena dibatasi oleh RLS.
   - `SUPABASE_SERVICE_ROLE_KEY` (`sb_secret_...`) bersifat **rahasia server-only**, hanya dipakai di `src/app/api/**` dan tidak boleh diawali `NEXT_PUBLIC_` atau di-commit ke Git.
2. **Pemisahan data rahasia (`item_secrets`):**
   - Ciri khusus barang temuan (`secret_detail`) **tidak disimpan** di tabel `items`, melainkan di tabel terpisah `public.item_secrets`.
   - Policy RLS `item_secrets_owner_or_admin` memastikan hanya **pembuat laporan** dan **admin** yang dapat mengaksesnya.
3. **Penyembunyian data kontak (`contact_note`):**
   - Endpoint publik (`GET /api/items` dan `GET /api/items/:id` untuk non-pemilik/non-admin) wajib menghapus field `contact_note` dan tidak menyertakan `secret_detail`.
4. **Row Level Security (RLS) aktif di seluruh 10 tabel:**
   - Fungsi `public.is_admin()` memeriksa `role = 'admin'` dan `is_active = true` di `public.profiles`.
   - Endpoint backend tetap melakukan pengecekan login (`401`) dan otorisasi pemilik/admin (`403`) secara eksplisit.
5. **Validasi upload file:**
   - Dibatasi ganda di API dan konfigurasi bucket `item-photos`: maksimal **3 foto per laporan**, **2 MB per file** (`2097152` bytes), format `image/jpeg`, `image/png`, `image/webp`.

---

## 4. Alur Data & Status Laporan

```mermaid
flowchart LR
  O["open (baru dibuat)"] -->|"matching skor >= 60"| M["matched (ada saran cocok)"]
  O -->|"ada klaim diajukan"| C["claimed (sedang diklaim)"]
  M -->|"ada klaim diajukan"| C
  C -->|"klaim ditolak admin"| R["kembali ke open / matched"]
  C -->|"klaim disetujui & diserahkan (admin)"| S["resolved (selesai)"]
  O -.->|"diarsipkan admin"| A["archived"]
  S -.->|"diarsipkan admin"| A
```

| Status | Arti |
|---|---|
| `open` | Laporan baru dibuat, belum ada kecocokan maupun klaim |
| `matched` | Sistem menemukan pasangan laporan berlawanan dengan skor ≥ 60 |
| `claimed` | Ada klaim berstatus `pending` yang sedang menunggu verifikasi admin |
| `resolved` | Klaim disetujui, barang sudah diserahkan, ditandai selesai oleh admin |
| `archived` | Laporan lama/duplikat yang diarsipkan oleh admin |

---

## 5. Arsitektur Pencocokan Otomatis (Matching)

Pencocokan dijalankan di backend setiap kali laporan dibuat (`POST /api/items`) atau diubah (`PUT /api/items/:id`), membandingkan dengan laporan bertipe berlawanan (`lost` ↔ `found`) yang belum berstatus `resolved` atau `archived`.

| Kriteria | Bobot Skor |
|---|---|
| Kategori sama (`category_id`) | `+40` |
| Lokasi sama (`location_id`) | `+20` |
| Selisih `incident_date` ≤ 7 hari | `+20` |
| Irisan kata kunci `title` + `description` (tanpa stopword, min. 3 huruf) | `+7` per kata (maks. `+20`) |
| **Ambang kecocokan** | **Skor ≥ `60`** → disimpan ke tabel `matches` |

```mermaid
sequenceDiagram
  participant U as User (Browser)
  participant API as POST /api/items
  participant MS as Matching Service
  participant DB as Supabase DB

  U->>API: Kirim data laporan baru
  API->>DB: INSERT items (+ item_secrets jika found)
  API->>MS: runMatching(item.id)
  MS->>DB: SELECT kandidat tipe berlawanan (open/matched/claimed)
  MS->>MS: Hitung skor kecocokan (0-100)
  alt Skor >= 60 & pasangan baru
    MS->>DB: UPSERT matches
    MS->>DB: UPDATE items.status = 'matched' (jika masih 'open')
    MS->>DB: INSERT notifications (kedua pemilik)
  end
  API-->>U: 201 Created { id, status, matches_found }
```

---

## 6. Arsitektur Notifikasi In-App

LostLink menggunakan **notifikasi in-app** yang disimpan di tabel `public.notifications` (tanpa Firebase Cloud Messaging, SMS, maupun WhatsApp API) agar 100% gratis dan sederhana.

| Kejadian Pemicu | Penerima | Modul Pemicu |
|---|---|---|
| Kecocokan baru ditemukan (skor ≥ 60) | Pemilik laporan hilang & temuan | Backend Andrian (`matching-service`) |
| Klaim baru diajukan | Admin & pembuat laporan temuan | Backend Ahmad (`/api/claims`) |
| Klaim disetujui / ditolak admin | Pengaju klaim | Backend Ahmad (`PATCH /api/claims/:id`) |
| Komentar baru ditambahkan | Pembuat laporan | Backend Desi (`/api/items/:id/comments`) |
| Laporan ditandai `resolved` | Pembuat laporan | Backend Andrian (`/api/items/:id/status`) |

> **Catatan skema:** kolom `notifications.title` bersifat `NOT NULL`, jadi setiap proses insert notifikasi wajib menyertakan `title` dan `message`.

---

## 7. Ringkasan Penyelarasan Skema (PDF Awal → SQL Resmi `001`–`003`)

Agar tidak ada ketidaksinkronan antara dokumen dan database, seluruh tim wajib menggunakan penamaan versi SQL `001`–`003`:

| Rencana Awal (PDF) | Skema Resmi Saat Ini | Keterangan |
|---|---|---|
| `items.user_id` | `items.reporter_id` | FK ke `profiles.id` |
| `items.event_date` | `items.incident_date` | Tipe `date` |
| `items.secret_detail` | `item_secrets.secret_detail` | Dipisah ke tabel `item_secrets` untuk keamanan |
| `items.status`: `reported`, `completed` | `open`, `matched`, `claimed`, `resolved`, `archived` | Dibatasi `CHECK` constraint |
| `categories.id`, `locations.id` (`int`) | `uuid` | Konsisten memakai `gen_random_uuid()` |
| `item_photos.url` | `storage_path`, `public_url`, `sort_order` | `sort_order` bernilai `1..3` |
| `claims.proof_description` | `claims.proof_note` | + `admin_note`, `lost_item_id`, `proof_photo_url` (`003`) |
| `comments.user_id`, `content` | `comments.author_id`, `comments.body` | FK ke `profiles.id` |
| `notifications` (tanpa `title`) | Wajib ada `title` + `message` | `title` bertipe `text NOT NULL` |
| `profiles.email` | Ditambahkan di `003` | `text UNIQUE` |
