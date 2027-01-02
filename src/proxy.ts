import { NextResponse } from "next/server";
import type { NextRequest } from "next/server";
import { requireAdmin } from "@/lib/auth";

/**
 * Next.js 16 Proxy (pengganti `middleware.ts`) untuk proteksi boundary pada route `/api/admin/:path*`.
 *
 * Catatan:
 * - Proxy ini memeriksa header `Authorization: Bearer <access_token>`, status `is_active`, dan `role === 'admin'`.
 * - Sesuai rekomendasi Next.js 16, setiap Route Handler admin (termasuk di luar `/api/admin/*`,
 *   seperti `PATCH /api/claims/:id` atau `PATCH /api/items/:id/status`) tetap WAJIB memanggil
 *   `requireAdmin(req)` dari `@/lib/auth`.
 */
export async function proxy(request: NextRequest) {
  const auth = await requireAdmin(request);
  if (!auth.ok) {
    return auth.response;
  }

  return NextResponse.next();
}

export const config = {
  matcher: ["/api/admin/:path*"],
};
