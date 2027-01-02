import { NextResponse } from "next/server";
import {
  errorResponse,
  getSupabaseAdminClient,
  getSupabaseAnonClient,
  type UserRole,
} from "@/lib/auth";

interface LoginProfileRow {
  id: string;
  full_name: string;
  email: string | null;
  role: UserRole;
  is_active: boolean;
}

export async function POST(req: Request) {
  let body: unknown;
  try {
    body = await req.json();
  } catch {
    return errorResponse(400, "Format body JSON tidak valid.");
  }

  if (typeof body !== "object" || body === null || Array.isArray(body)) {
    return errorResponse(400, "Body permintaan harus berupa objek JSON.");
  }

  const { email, password } = body as Record<string, unknown>;
  const details: string[] = [];

  const normalizedEmail =
    typeof email === "string" ? email.trim().toLowerCase() : "";
  if (!normalizedEmail) {
    details.push("email wajib diisi.");
  }

  if (typeof password !== "string" || password.length === 0) {
    details.push("password wajib diisi.");
  }

  if (details.length > 0) {
    return errorResponse(400, "Email dan password wajib diisi.", details);
  }

  let supabaseAnon;
  let supabaseAdmin;
  try {
    supabaseAnon = getSupabaseAnonClient();
    supabaseAdmin = getSupabaseAdminClient();
  } catch (err) {
    console.error("Supabase config error:", err);
    return errorResponse(500, "Konfigurasi autentikasi server belum lengkap.");
  }

  const { data: signInData, error: signInError } =
    await supabaseAnon.auth.signInWithPassword({
      email: normalizedEmail,
      password: password as string,
    });

  if (signInError || !signInData.session || !signInData.user) {
    if (signInError?.code === "email_not_confirmed") {
      return errorResponse(
        403,
        "Email belum dikonfirmasi. Silakan cek kotak masuk email Anda."
      );
    }
    return errorResponse(401, "Email atau password salah.");
  }

  const { data: profile, error: profileError } = await supabaseAdmin
    .from("profiles")
    .select("id, full_name, email, role, is_active")
    .eq("id", signInData.user.id)
    .maybeSingle<LoginProfileRow>();

  if (profileError) {
    console.error("Error mengambil profil saat login:", profileError.message);
    return errorResponse(500, "Gagal memuat profil pengguna.");
  }

  if (!profile) {
    return errorResponse(401, "Profil pengguna tidak ditemukan.");
  }

  if (!profile.is_active) {
    return errorResponse(
      403,
      "Akun Anda sedang dinonaktifkan. Silakan hubungi admin."
    );
  }

  return NextResponse.json(
    {
      access_token: signInData.session.access_token,
      user: {
        id: profile.id,
        full_name: profile.full_name,
        email: profile.email ?? signInData.user.email ?? normalizedEmail,
        role: profile.role,
      },
    },
    { status: 200 }
  );
}
