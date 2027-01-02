import { NextResponse } from "next/server";
import {
  errorResponse,
  getSupabaseAdminClient,
  requireAuth,
} from "@/lib/auth";

export async function POST(req: Request) {
  const auth = await requireAuth(req);
  if (!auth.ok) {
    return auth.response;
  }

  let supabaseAdmin;
  try {
    supabaseAdmin = getSupabaseAdminClient();
  } catch (err) {
    console.error("Supabase config error:", err);
    return errorResponse(500, "Konfigurasi autentikasi server belum lengkap.");
  }

  const { error } = await supabaseAdmin.auth.admin.signOut(auth.token, "local");
  if (error) {
    console.error("Supabase logout error:", error.message);
    return errorResponse(500, "Gagal mengakhiri sesi pengguna.");
  }

  return NextResponse.json({ logged_out: true }, { status: 200 });
}
