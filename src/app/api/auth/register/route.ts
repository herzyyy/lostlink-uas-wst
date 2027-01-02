import { NextResponse } from "next/server";
import {
  errorResponse,
  getSupabaseAdminClient,
  getSupabaseAnonClient,
} from "@/lib/auth";

const EMAIL_REGEX = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const MIN_PASSWORD_LENGTH = 8;

function isDuplicateAuthError(error: {
  code?: string;
  message?: string;
  status?: number;
}): boolean {
  const code = error.code?.toLowerCase() ?? "";
  const message = error.message?.toLowerCase() ?? "";
  return (
    code === "user_already_exists" ||
    code === "email_exists" ||
    message.includes("already registered") ||
    message.includes("already been registered") ||
    message.includes("already exists")
  );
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

  const { full_name, email, password, phone } = body as Record<string, unknown>;
  const details: string[] = [];

  if (typeof full_name !== "string" || full_name.trim().length < 2) {
    details.push("full_name wajib diisi (minimal 2 karakter).");
  }

  const normalizedEmail =
    typeof email === "string" ? email.trim().toLowerCase() : "";
  if (!normalizedEmail || !EMAIL_REGEX.test(normalizedEmail)) {
    details.push("email wajib diisi dengan format yang valid.");
  }

  if (typeof password !== "string" || password.length < MIN_PASSWORD_LENGTH) {
    details.push(`password minimal ${MIN_PASSWORD_LENGTH} karakter.`);
  }

  if (phone !== undefined && phone !== null && typeof phone !== "string") {
    details.push("phone harus berupa teks.");
  }

  if (details.length > 0) {
    return errorResponse(400, "Data registrasi tidak valid.", details);
  }

  const trimmedFullName = (full_name as string).trim();
  const normalizedPhone =
    typeof phone === "string" && phone.trim().length > 0 ? phone.trim() : null;

  let supabaseAnon;
  let supabaseAdmin;
  try {
    supabaseAnon = getSupabaseAnonClient();
    supabaseAdmin = getSupabaseAdminClient();
  } catch (err) {
    console.error("Supabase config error:", err);
    return errorResponse(500, "Konfigurasi autentikasi server belum lengkap.");
  }

  const { data: existingProfile, error: existingProfileError } =
    await supabaseAdmin
      .from("profiles")
      .select("id")
      .eq("email", normalizedEmail)
      .maybeSingle();

  if (existingProfileError) {
    console.error(
      "Error memeriksa duplikasi email di profiles:",
      existingProfileError.message
    );
    return errorResponse(500, "Gagal memproses registrasi pengguna.");
  }

  if (existingProfile) {
    return errorResponse(409, "Email sudah terdaftar.");
  }

  const { data: signUpData, error: signUpError } =
    await supabaseAnon.auth.signUp({
      email: normalizedEmail,
      password: password as string,
      options: {
        data: {
          full_name: trimmedFullName,
        },
      },
    });

  if (signUpError) {
    if (isDuplicateAuthError(signUpError)) {
      return errorResponse(409, "Email sudah terdaftar.");
    }

    if (signUpError.status === 400 || signUpError.status === 422) {
      return errorResponse(400, "Data registrasi tidak valid.", [
        signUpError.message,
      ]);
    }

    console.error("Supabase signUp error:", signUpError.message);
    return errorResponse(500, "Gagal membuat akun pengguna.");
  }

  const createdUser = signUpData.user;
  if (!createdUser) {
    return errorResponse(500, "Gagal membuat akun pengguna.");
  }

  // Supabase mengembalikan user dengan identities kosong saat email sudah ada (proteksi enumerasi).
  if (
    Array.isArray(createdUser.identities) &&
    createdUser.identities.length === 0
  ) {
    return errorResponse(409, "Email sudah terdaftar.");
  }

  const { error: profileError } = await supabaseAdmin.from("profiles").insert({
    id: createdUser.id,
    full_name: trimmedFullName,
    email: normalizedEmail,
    phone: normalizedPhone,
    role: "user",
    is_active: true,
  });

  if (profileError) {
    try {
      const { error: deleteError } =
        await supabaseAdmin.auth.admin.deleteUser(createdUser.id);
      if (deleteError) {
        console.error(
          "Gagal membersihkan auth user setelah insert profile gagal:",
          deleteError.message
        );
      }
    } catch (cleanupErr) {
      console.error(
        "Exception saat membersihkan auth user setelah insert profile gagal:",
        cleanupErr
      );
    }

    if (profileError.code === "23505") {
      return errorResponse(409, "Email sudah terdaftar.");
    }

    console.error("Error insert public.profiles:", profileError.message);
    return errorResponse(
      500,
      "Gagal menyimpan profil pengguna. Silakan coba lagi."
    );
  }

  return NextResponse.json(
    {
      user: {
        id: createdUser.id,
        full_name: trimmedFullName,
        email: normalizedEmail,
        role: "user" as const,
      },
    },
    { status: 201 }
  );
}
