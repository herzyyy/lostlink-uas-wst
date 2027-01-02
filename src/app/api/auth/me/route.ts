import { NextResponse } from "next/server";
import { requireAuth } from "@/lib/auth";

export async function GET(req: Request) {
  const auth = await requireAuth(req);
  if (!auth.ok) {
    return auth.response;
  }

  const { id, full_name, email, phone, role, avatar_url, is_active } = auth.user;
  return NextResponse.json(
    {
      id,
      full_name,
      email,
      phone,
      role,
      avatar_url,
      is_active,
    },
    { status: 200 }
  );
}
