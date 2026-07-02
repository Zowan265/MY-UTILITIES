/**
 * Authenticated user endpoint — RLS-scoped client on ctx.supabase.
 *
 * Requires: Authorization: Bearer <user JWT>
 * Platform verify_jwt = true (default) + handler auth: "user"
 *
 * Example table (create in Supabase SQL editor if you add relational data):
 *   create table public.profiles (id uuid primary key, full_name text);
 *   alter table public.profiles enable row level security;
 */
import { withSupabase } from "@supabase/server";

export default {
  fetch: withSupabase({ auth: "user" }, async (_req, ctx) => {
    const userId = ctx.userClaims?.id ?? ctx.jwtClaims?.sub ?? null;

    // Example: read rows visible to this user via RLS
    const { data, error } = await ctx.supabase
      .from("profiles")
      .select("id, full_name")
      .limit(20);

    if (error) {
      return Response.json(
        {
          user_id: userId,
          message: error.message,
          hint: "Create public.profiles with RLS, or point this handler at your table.",
        },
        { status: error.code === "PGRST116" ? 404 : 400 },
      );
    }

    return Response.json({
      user_id: userId,
      auth_mode: ctx.authMode,
      profiles: data ?? [],
    });
  }),
};
