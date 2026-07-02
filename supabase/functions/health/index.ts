/**
 * Public health check (no Supabase credentials required).
 *
 * Deploy: supabase functions deploy health
 * Invoke:  curl https://<ref>.supabase.co/functions/v1/health
 */
import { withSupabase } from "@supabase/server";

export default {
  fetch: withSupabase({ auth: "none" }, async () => {
    return Response.json({
      ok: true,
      service: "smartpay-utilities",
      component: "edge-health",
      time: new Date().toISOString(),
    });
  }),
};
