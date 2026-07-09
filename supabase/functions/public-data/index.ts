/**
 * Publishable-key endpoint — RLS-scoped client on ctx.supabase.
 *
 * Invoke with:
 *   curl -H "apikey: $SUPABASE_PUBLISHABLE_KEY" https://<ref>.supabase.co/functions/v1/public-data
 *
 * verify_jwt = false in config.toml (publishable key is not a user JWT).
 */
import { withSupabase } from "@supabase/server";

export default {
  fetch: withSupabase({ auth: "publishable" }, async (_req, ctx) => {
    const { count, error } = await ctx.supabase
      .from("document_store")
      .select("*", { count: "exact", head: true })
      .eq("collection", "providers");

    if (error) {
      return Response.json(
        {
          ok: false,
          message: error.message,
          hint: "Ensure public.document_store exists and RLS policies allow publishable reads.",
        },
        { status: 400 },
      );
    }

    return Response.json({
      ok: true,
      auth_mode: ctx.authMode,
      auth_key_name: ctx.authKeyName,
      provider_documents: count ?? 0,
    });
  }),
};
