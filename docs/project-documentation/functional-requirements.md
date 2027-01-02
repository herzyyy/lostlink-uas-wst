# Functional Requirements – LostLink

Dokumen ini mendefinisikan **16 Kebutuhan Fungsional (`FR-01` s.d. `FR-16`)** beserta **10 Aturan Bisnis (`R-01` s.d. `R-10`)** untuk aplikasi **LostLink** (Platform Barang Hilang & Ditemukan Berbasis Web – UAS Web Software Tools Kelompok 2, **Issue #15**).

> **Status dokumen:** Draf terverifikasi terhadap implementasi repo & skema SQL resmi (`001_init_lostlink.sql`, `002_rls_and_storage.sql`, `003_matches_claims_profiles_rls.sql`), siap digabungkan oleh **Desi Kurniasih** (Dokumentasi) ke dokumen formal **Project Documentation (PDF)**.

---

## 1. Definisi Aktor

| Aktor | Deskripsi |
|---|---|
| **Publik** | Pengunjung yang belum login; dapat menjelajahi laporan umum, kategori, lokasi, dan komentar tanpa melihat data rahasia/kontak. |
| **User** | Pengguna terdaftar & aktif (`role: 'user'`, `is_active: true`); dapat membuat laporan, mengunggah foto, mengajukan klaim, menulis komentar, melihat kecocokan miliknya, dan menerima notifikasi. |
| **Admin** | Pengelola sistem aktif (`role: 'admin'`, `is_active: true`); memiliki seluruh hak akses tambahan untuk memverifikasi klaim, melihat `secret_detail`, mengelola status laporan, master data, pengguna, dan statistik admin. |
| **Sistem** | Proses otomatis di backend (mis. pencocokan laporan `lost` ↔ `found` dan pembuatan notifikasi in-app). |

---

## 2. Daftar Lengkap Functional Requirements (`FR-01` s.d. `FR-16`)

| Kode | Kebutuhan Fungsional | Aktor | Endpoint API Terkait | Penanggung Jawab | Status Saat Ini |
|---|---|---|---|---|---|
| **FR-01** | **Registrasi & Login Akun:** Sistem memungkinkan pengunjung mendaftarkan akun baru (`role: 'user'`, `is_active: true` di `public.profiles`) dan login memakai email & password untuk memperoleh `access_token` JWT Supabase Auth. | Publik | `POST /api/auth/register`<br>`POST /api/auth/login` | Ahmad | **Selesai (PR #40)** |
| **FR-02** | **Lihat Profil & Logout:** Sistem memungkinkan user login melihat data profil lengkap (`id`, `full_name`, `email`, `phone`, `role`, `avatar_url`, `is_active`) dan mengakhiri sesi aktif sehingga token tidak berlaku lagi. | User | `GET /api/auth/me`<br>`POST /api/auth/logout` | Ahmad | **Selesai (PR #40)** |
| **FR-03** | **Daftar, Pencarian & Filter Laporan:** Sistem menampilkan daftar laporan barang (`open`, `matched`, `claimed`, `resolved`, `archived`) dengan pagination (12 data/halaman), pencarian teks (`q` pada `title`/`description`), serta filter `type` (`lost`/`found`), `category_id` (`uuid`), `location_id` (`uuid`), `status`, dan rentang `incident_date` (`date_from`, `date_to`). | Publik | `GET /api/items` | Andrian & Jayady | Terjadwal (Minggu 3) |
| **FR-04** | **Detail Laporan dengan Proteksi Privasi:** Sistem menampilkan detail satu laporan beserta relasi kategori, lokasi, dan foto. Data sensitif `contact_note` dan `item_secrets.secret_detail` **hanya** dikirim kepada pemilik (`reporter_id`) atau admin. | Publik / Pemilik / Admin | `GET /api/items/:id` | Andrian & Jayady | Terjadwal (Minggu 3) |
| **FR-05** | **Buat Laporan Barang Hilang / Temuan:** Sistem memungkinkan user aktif membuat laporan bertipe `lost` atau `found` dengan `category_id` (`uuid`), `location_id` (`uuid`), `incident_date`, dan `contact_note` opsional. Untuk laporan `found`, `secret_detail` disimpan terpisah di tabel `public.item_secrets`. | User | `POST /api/items` | Andrian & Jayady | Terjadwal (Minggu 3) |
| **FR-06** | **Ubah & Hapus Laporan Barang:** Pemilik (`reporter_id`) atau admin dapat memperbarui laporan (`type` tidak dapat diubah; status `resolved`/`archived` terkunci) atau menghapus laporan beserta foto di storage. User biasa dilarang menghapus laporan berstatus `claimed` atau `resolved`. | Pemilik / Admin | `PUT /api/items/:id`<br>`DELETE /api/items/:id` | Andrian | Terjadwal (Minggu 3) |
| **FR-07** | **Upload Foto Laporan Barang:** Pemilik dapat mengunggah hingga **3 foto** (`sort_order` `1..3`) per laporan ke bucket Supabase Storage `item-photos` (`storage_path`, `public_url`), dengan batas maks. **2 MB** per file dan format **JPG / PNG / WEBP**. | Pemilik | `POST /api/items/:id/photos` | Andrian & Jayady | Terjadwal (Minggu 3) |
| **FR-08** | **Pencocokan Otomatis (`matches`):** Setiap kali laporan dibuat atau diubah, sistem membandingkan dengan laporan bertipe berlawanan (`lost` ↔ `found`) yang belum `resolved`/`archived` (bobot: kategori `+40`, lokasi `+20`, selisih `incident_date` ≤ 7 hari `+20`, kata kunci maks. `+20`). Skor ≥ `60` disimpan ke `public.matches`, status `open` berubah ke `matched`, dan pemilik dapat melihat daftar kecocokan. | Sistem / Pemilik / Admin | Otomatis di `POST`/`PUT /api/items`<br>`GET /api/items/:id/matches` | Andrian | Terjadwal (Minggu 4) |
| **FR-09** | **Pengajuan Klaim Barang Temuan:** User aktif dapat mengajukan klaim untuk laporan bertipe `found` (bukan milik sendiri) dengan `proof_note` wajib, `lost_item_id` opsional, dan `proof_photo_url` opsional. Sistem menolak klaim `pending` ganda, mengubah status laporan menjadi `claimed`, dan mengirim notifikasi ke admin serta pemilik laporan. | User | `POST /api/claims` | Ahmad | Terjadwal (Minggu 4) |
| **FR-10** | **Lihat Daftar & Status Klaim:** User dapat memantau daftar klaim miliknya sendiri, sedangkan admin dapat melihat seluruh klaim dengan filter status opsional (`pending` \| `approved` \| `rejected`). | User / Admin | `GET /api/claims` | Ahmad | Terjadwal (Minggu 4) |
| **FR-11** | **Verifikasi Klaim oleh Admin:** Admin dapat menyetujui (`approved`) atau menolak (`rejected`) klaim dengan membandingkan `proof_note` terhadap `item_secrets.secret_detail` dan **wajib mengisi `admin_note`**. Bila ditolak tanpa klaim `pending` lain, status item kembali ke `matched` (jika ada kecocokan) atau `open`. Pengaju klaim menerima notifikasi hasil verifikasi. | Admin | `PATCH /api/claims/:id` | Ahmad & Emilia | Terjadwal (Minggu 4) |
| **FR-12** | **Penyelesaian & Pengarsipan Status Laporan:** Admin dapat mengubah status laporan menjadi `resolved` (dari `claimed`, menandakan barang sudah dikembalikan) atau `archived` (laporan lama/duplikat), serta memicu notifikasi ke pembuat laporan saat berstatus `resolved`. | Admin | `PATCH /api/items/:id/status` | Andrian & Emilia | Terjadwal (Minggu 3–4) |
| **FR-13** | **Komentar Diskusi pada Laporan:** Publik dapat membaca komentar terurut kronologis (`author_id`, `body`, nama penulis dari `profiles.full_name`). User aktif dapat menambahkan komentar (memicu notifikasi ke `reporter_id` jika bukan pemilik), sedangkan pemilik komentar atau admin dapat menghapusnya. | Publik / User / Pemilik / Admin | `GET /api/items/:id/comments`<br>`POST /api/items/:id/comments`<br>`DELETE /api/comments/:id` | Desi | Terjadwal (Minggu 4) |
| **FR-14** | **Notifikasi In-App:** Sistem menyediakan notifikasi in-app di tabel `public.notifications` (tanpa Firebase, SMS, maupun WhatsApp API) dengan kolom wajib **`title`** dan **`message`** serta `link` dan `is_read`. User dapat melihat daftar notifikasi miliknya dan menandai telah dibaca. | User / Sistem | `GET /api/notifications`<br>`PATCH /api/notifications/:id/read` | Desi | Terjadwal (Minggu 4) |
| **FR-15** | **Manajemen Master Data Kategori & Lokasi:** Publik dapat melihat daftar kategori (`id` `uuid`, `name`, `slug`) dan lokasi (`id` `uuid`, `name`, `area`). Admin dapat menambah, mengubah, dan menghapus kategori maupun lokasi untuk menjaga konsistensi referensi laporan. | Publik / Admin | `GET/POST/PUT/DELETE /api/categories(/:id)`<br>`GET/POST/PUT/DELETE /api/locations(/:id)` | Adrian W. | Terjadwal (Minggu 3) |
| **FR-16** | **Statistik & Manajemen Pengguna Admin:** Sistem menyajikan ringkasan statistik (`total_items`, `lost_items`, `found_items`, `returned_items` = jumlah item `resolved`; tambahan `pending_claims` dan `total_users` khusus admin). Admin juga dapat melihat daftar pengguna (`profiles`) serta mengubah `role` (`user`/`admin`) atau `is_active` (`true`/`false`). | User / Admin | `GET /api/stats`<br>`GET /api/admin/users`<br>`PATCH /api/admin/users/:id` | Andrian, Ahmad & Emilia | Terjadwal (Minggu 3–4) |

---

## 3. Aturan Bisnis (`R-01` s.d. `R-10`)

Aturan berikut mengikat implementasi backend, validasi database, serta pengujian QA:

| Kode | Aturan Bisnis |
|---|---|
| **R-01** | Hanya user login dengan status aktif (`profiles.is_active = true`) yang boleh membuat laporan, klaim, dan komentar. |
| **R-02** | Hanya pembuat laporan (`items.reporter_id`) atau admin yang boleh mengubah atau menghapus laporan. |
| **R-03** | Laporan berstatus `claimed` atau `resolved` tidak boleh dihapus oleh user biasa (`403 Forbidden`). |
| **R-04** | Klaim hanya dapat diajukan untuk laporan bertipe `'found'` dan tidak boleh diajukan oleh pembuat laporan itu sendiri. |
| **R-05** | Satu user hanya boleh memiliki maksimal 1 klaim berstatus `'pending'` per laporan (dijaga unique partial index `idx_claims_one_pending_per_user`). |
| **R-06** | Laporan bertipe `'found'` menyimpan ciri khusus (`secret_detail`) pada tabel terpisah `public.item_secrets` untuk keperluan verifikasi admin. |
| **R-07** | `secret_detail` dan `contact_note` tidak pernah ditampilkan ke publik. |
| **R-08** | Maksimal **3 foto** per laporan, ukuran maks. **2 MB** per file (`2097152` bytes), format **JPG / PNG / WEBP**. |
| **R-09** | Admin wajib mengisi `admin_note` saat menyetujui (`approved`) atau menolak (`rejected`) klaim. |
| **R-10** | Hanya admin yang dapat mengubah status laporan menjadi `resolved` atau `archived`. |

---

## 4. Ringkasan Penyelarasan dengan Skema SQL Resmi (`001`–`003`)

Agar dokumentasi dan kode seluruh anggota tetap seragam, istilah berikut yang wajib dipakai dalam laporan akhir:

| Aspek | Istilah Lama (Draft Awal) | Skema Resmi Saat Ini (`001`–`003`) |
|---|---|---|
| Status laporan (`items.status`) | `reported`, `completed` | `open`, `matched`, `claimed`, `resolved`, `archived` |
| Ciri rahasia barang temuan | Kolom `items.secret_detail` | Tabel terpisah `public.item_secrets` (`secret_detail`) |
| Tipe ID kategori & lokasi | Integer (`int`) | **`uuid`** (`gen_random_uuid()`) |
| Pemilik & tanggal kejadian item | `items.user_id`, `items.event_date` | `items.reporter_id`, `items.incident_date` |
| Data foto barang (`item_photos`) | `url` | `storage_path`, `public_url`, `sort_order` (`1..3`) |
| Data klaim (`claims`) | `proof_description` | `proof_note`, `admin_note`, `lost_item_id`, `proof_photo_url` |
| Data komentar (`comments`) | `user_id`, `content` | `author_id`, `body` |
| Notifikasi (`notifications`) | Tanpa `title` / rencana eksternal | Notifikasi **in-app** (tanpa Firebase/WA/SMS), wajib ada **`title`** (`NOT NULL`) dan **`message`** |
| Email di profil (`profiles`) | Tidak ada | `profiles.email` (`text unique`, ditambahkan di migrasi `003`) |

---

## 5. Catatan untuk Penggabungan Dokumen

- File ini disiapkan agar dapat langsung dirujuk dan digabungkan oleh **Desi Kurniasih** (Dokumentasi) ke dokumen formal **Project Documentation (PDF)**, serta dipakai oleh **Adrian Wahyuda A.P.** (QA / Tester) sebagai acuan penyusunan skenario uji **Testing Report**.
- Status implementasi pada tabel Bagian 2 akan diperbarui seiring merged-nya Pull Request fitur pada Minggu 3–4 (`develop`).
