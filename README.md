# LostLink - Platform Barang Hilang & Ditemukan

Proyek UAS **Web Software Tools** - Kelompok 2.

LostLink adalah aplikasi web untuk melaporkan barang **hilang** atau **temuan**, mencocokkan laporan secara otomatis, dan memverifikasi klaim pemilik melalui admin.

- Live App: _(akan diisi setelah deploy)_
- Akun demo: _(akan diisi oleh Agung)_

## Fitur Utama
- Autentikasi dan role (pengunjung, user, admin)
- CRUD laporan barang hilang/temuan + upload foto
- Pencarian dan filter
- Pencocokan otomatis laporan hilang dengan temuan
- Klaim dan verifikasi admin
- Komentar dan notifikasi in-app
- Dashboard statistik dan panel admin

## Tech Stack
Next.js (App Router, TypeScript), Tailwind CSS, Supabase (PostgreSQL, Auth, Storage), Vercel.

## Prasyarat
- Node.js >= 20
- npm >= 10
- Git

## Instalasi
```bash
git clone https://github.com/herzyyy/lostlink-uas-wst.git
cd lostlink-uas-wst
git checkout develop
npm install
copy .env.example .env.local     # Windows (Mac/Linux: cp)
# isi nilai .env.local (minta ke Agung)
npm run dev
```
Buka http://localhost:3000

## Script
| Perintah | Fungsi |
|---|---|
| `npm run dev` | Menjalankan mode pengembangan |
| `npm run build` | Build produksi |
| `npm run start` | Menjalankan hasil build |
| `npm run lint` | Mengecek kualitas kode |

## Struktur Folder
```
docs/          dokumentasi (project, technical, testing, user-manual, design, contribution)
supabase/      migrasi database dan seed
src/app/       halaman dan API routes
src/components komponen UI bersama
src/lib/       helper (supabase, auth, matching)
tests/         pengujian
.github/       template PR dan Issue
```

## Alur Kolaborasi
- Jangan push langsung ke `main` atau `develop`.
- Satu Issue = satu branch = satu Pull Request ke `develop`.
- Nama branch: `feature/<modul>-<nama>`, `fix/<bug>-<nama>`, `docs/<topik>-<nama>`.
- Format commit: `feat:`, `fix:`, `docs:`, `test:`, `chore:`, `refactor:`.
- Minimal 1 reviewer sebelum merge.

## Anggota Kelompok 2
| Nama | Peran |
|---|---|
| Helmi Rizki Pauzi | Project Manager |
| Abdullah Andrian Saputra | Tech Lead / Backend |
| Ahmad Hardiansyah | Backend |
| Aden Wildan Zamzami | Frontend |
| Jayady Managam Gultom | Frontend |
| Agung Dwi Pradipta | Database & Deployment |
| Emilia Putri | UI/UX Designer |
| Desi Kurniasih | Dokumentasi |
| Adrian Wahyuda Aditya Pratama | QA / Tester |
| Irfan Muhamad Ilham | Presentasi & User Manual |
