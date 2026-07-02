/**
 * Internal / admin endpoint — secret key on apikey header (bypasses RLS via supabaseAdmin).
 *
 * Invoke with:
 *   curl -H "apikey: $SUPABASE_SECRET_KEY" https://<ref>.supabase.co/functions/v1/internal
 *
 * verify_jwt = false in config.toml (secret key is not a user JWT).
 */
import { withSupabase } from "@supabase/server";

export default {
  fetch: withSupabase({ auth: "secret" }, async (_req, ctx) => {
    const { count, error } = await ctx.supabaseAdmin
      .from("document_store")
      .select("*", { count: "exact", head: true });

    if (error) {
      return Response.json(
        {
          ok: false,
          message: error.message,
          hint: "Ensure public.document_store exists (see backend/supabase/document_store.sql).",
        },
        { status: 400 },
      );
    }

    return Response.json({
      ok: true,
      auth_mode: ctx.authMode,
      auth_key_name: ctx.authKeyName,
      document_store_rows: count ?? 0,
    });
  }),
};
