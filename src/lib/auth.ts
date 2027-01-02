import { createClient, type SupabaseClient } from "@supabase/supabase-js";
import { NextResponse } from "next/server";

export type UserRole = "user" | "admin";

export interface AuthUser {
  id: string;
  full_name: string;
  email: string;
  phone: string | null;
  avatar_url: string | null;
  role: UserRole;
  is_active: boolean;
}

export type AuthResult =
  | { ok: true; user: AuthUser; token: string }
  | { ok: false; response: NextResponse };

interface ProfileRow {
  id: string;
  full_name: string;
  email: string | null;
  phone: string | null;
  avatar_url: string | null;
  role: UserRole;
  is_active: boolean;
}

type ResolveAuthResult =
  | { status: "ok"; user: AuthUser; token: string }
  | { status: "unauthenticated"; message: string }
  | { status: "inactive"; message: string }
  | { status: "error"; message: string };

const PROFILE_SELECT_COLUMNS =
  "id, full_name, email, phone, avatar_url, role, is_active";

const STATELESS_AUTH_OPTIONS = {
  autoRefreshToken: false,
  persistSession: false,
  detectSessionInUrl: false,
} as const;

/**
 * Error response helper sesuai kontrak API LostLink (`docs/technical/api-documentation.md`).
 */
export function errorResponse(
  status: number,
  error: string,
  details?: string[]
): NextResponse {
  const payload: { error: string; details?: string[] } = { error };
  if (details && details.length > 0) {
    payload.details = details;
  }
  return NextResponse.json(payload, { status });
}

function getRequiredEnv(name: string): string {
  const value = process.env[name];
  if (!value) {
    throw new Error(`Environment variable ${name} belum dikonfigurasi.`);
  }
  return value;
}

/**
 * Client Supabase anon (publishable key) untuk operasi auth publik seperti signUp/signInWithPassword.
 * Dibuat lazily agar build tidak gagal bila `.env.local` belum tersedia saat compile.
 */
export function getSupabaseAnonClient(): SupabaseClient {
  const url = getRequiredEnv("NEXT_PUBLIC_SUPABASE_URL");
  const anonKey = getRequiredEnv("NEXT_PUBLIC_SUPABASE_ANON_KEY");
  return createClient(url, anonKey, { auth: STATELESS_AUTH_OPTIONS });
}

/**
 * Client Supabase admin (service-role / secret key) — KHUSUS SERVER / API ROUTES.
 * Jangan pernah diekspos atau diimpor ke komponen client.
 */
export function getSupabaseAdminClient(): SupabaseClient {
  const url = getRequiredEnv("NEXT_PUBLIC_SUPABASE_URL");
  const serviceRoleKey = getRequiredEnv("SUPABASE_SERVICE_ROLE_KEY");
  return createClient(url, serviceRoleKey, { auth: STATELESS_AUTH_OPTIONS });
}

/**
 * Mengambil access token dari header `Authorization: Bearer <access_token>`.
 */
export function extractBearerToken(req: Request): string | null {
  const header = req.headers.get("authorization");
  if (!header) {
    return null;
  }
  const match = header.trim().match(/^Bearer\s+(\S+)$/i);
  return match ? match[1] : null;
}

async function resolveAuth(req: Request): Promise<ResolveAuthResult> {
  const token = extractBearerToken(req);
  if (!token) {
    return {
      status: "unauthenticated",
      message: "Token autentikasi tidak ditemukan. Silakan login terlebih dahulu.",
    };
  }

  let supabaseAdmin: SupabaseClient;
  try {
    supabaseAdmin = getSupabaseAdminClient();
  } catch (err) {
    console.error("Supabase config error:", err);
    return {
      status: "error",
      message: "Konfigurasi autentikasi server belum lengkap.",
    };
  }

  const { data: userData, error: authError } =
    await supabaseAdmin.auth.getUser(token);

  if (authError || !userData.user) {
    return {
      status: "unauthenticated",
      message: "Token tidak valid atau sudah kedaluwarsa. Silakan login ulang.",
    };
  }

  const { data: profile, error: profileError } = await supabaseAdmin
    .from("profiles")
    .select(PROFILE_SELECT_COLUMNS)
    .eq("id", userData.user.id)
    .maybeSingle<ProfileRow>();

  if (profileError) {
    console.error("Error mengambil profil pengguna:", profileError.message);
    return {
      status: "error",
      message: "Gagal memverifikasi profil pengguna.",
    };
  }

  if (!profile) {
    return {
      status: "unauthenticated",
      message: "Profil pengguna tidak ditemukan.",
    };
  }

  if (!profile.is_active) {
    return {
      status: "inactive",
      message: "Akun Anda sedang dinonaktifkan. Silakan hubungi admin.",
    };
  }

  return {
    status: "ok",
    token,
    user: {
      id: profile.id,
      full_name: profile.full_name,
      email: profile.email ?? userData.user.email ?? "",
      phone: profile.phone,
      avatar_url: profile.avatar_url,
      role: profile.role,
      is_active: profile.is_active,
    },
  };
}

/**
 * Mengambil user terautentikasi yang aktif dari header `Authorization: Bearer <token>`.
 * Mengembalikan `null` jika tidak ada token, token tidak valid, profil tidak ada, atau akun nonaktif.
 * Cocok dipakai pada endpoint publik yang memiliki data tambahan untuk pemilik/admin (mis. GET /api/items/:id).
 */
export async function getAuthUser(req: Request): Promise<AuthUser | null> {
  const result = await resolveAuth(req);
  return result.status === "ok" ? result.user : null;
}

/**
 * Wajib login & akun aktif.
 * - `401` jika token tidak ada / tidak valid / kedaluwarsa / profil tidak ditemukan.
 * - `403` jika `profiles.is_active === false`.
 * - `500` jika konfigurasi/query server bermasalah.
 */
export async function requireAuth(req: Request): Promise<AuthResult> {
  const result = await resolveAuth(req);

  if (result.status === "ok") {
    return { ok: true, user: result.user, token: result.token };
  }

  if (result.status === "inactive") {
    return { ok: false, response: errorResponse(403, result.message) };
  }

  if (result.status === "error") {
    return { ok: false, response: errorResponse(500, result.message) };
  }

  return { ok: false, response: errorResponse(401, result.message) };
}

/**
 * Wajib login, akun aktif, dan `role === 'admin'`.
 * - `401` jika belum login / token tidak valid.
 * - `403` jika akun nonaktif atau bukan admin.
 */
export async function requireAdmin(req: Request): Promise<AuthResult> {
  const auth = await requireAuth(req);
  if (!auth.ok) {
    return auth;
  }

  if (auth.user.role !== "admin") {
    return {
      ok: false,
      response: errorResponse(
        403,
        "Akses ditolak. Hanya admin yang dapat mengakses endpoint ini."
      ),
    };
  }

  return auth;
}
