import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

function json(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const admin = createClient(supabaseUrl, serviceKey);

    const body = await req.json().catch(() => ({}));
    const action = body.action as string | undefined;

    if (action === "start") {
      const mode = body.mode === "link" ? "link" : "login";
      let linkUserId: string | null = null;

      if (mode === "link") {
        const authHeader = req.headers.get("authorization") ?? "";
        const jwt = authHeader.replace(/^Bearer\s+/i, "").trim();
        if (!jwt) return json({ error: "Требуется авторизация" }, 401);
        const { data: userData, error: userErr } = await admin.auth.getUser(jwt);
        if (userErr || !userData.user) {
          return json({ error: "Недействительная сессия" }, 401);
        }
        linkUserId = userData.user.id;
      }

      // Ensure bot username & webhook are initialized once
      const { data: botToken } = await admin.rpc("_get_server_secret", {
        p_key: "telegram_bot_token",
      });
      if (!botToken) return json({ error: "Telegram bot not configured" }, 500);

      let { data: botUsername } = await admin.rpc("_get_server_secret", {
        p_key: "telegram_bot_username",
      });

      if (!botUsername) {
        const meRes = await fetch(`https://api.telegram.org/bot${botToken}/getMe`);
        const meJson = await meRes.json();
        if (!meJson.ok || !meJson.result?.username) {
          return json({ error: "Invalid Telegram bot token" }, 500);
        }
        botUsername = meJson.result.username;
        await admin.rpc("_set_server_secret", {
          p_key: "telegram_bot_username",
          p_value: botUsername,
        });

        const { data: webhookSecret } = await admin.rpc("_get_server_secret", {
          p_key: "telegram_webhook_secret",
        });
        const webhookUrl = `${supabaseUrl}/functions/v1/telegram-bot-webhook`;
        await fetch(`https://api.telegram.org/bot${botToken}/setWebhook`, {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({
            url: webhookUrl,
            secret_token: webhookSecret,
            allowed_updates: ["message"],
          }),
        });
      }

      const bytes = new Uint8Array(16);
      crypto.getRandomValues(bytes);
      const token = Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");

      const { error } = await admin.from("telegram_auth_sessions").insert({
        token,
        status: "pending",
        mode,
        user_id: linkUserId,
      });
      if (error) return json({ error: error.message }, 500);

      const startPrefix = mode === "link" ? "link" : "auth";
      return json({
        token,
        bot_username: botUsername,
        bot_url: `https://t.me/${botUsername}?start=${startPrefix}_${token}`,
      });
    }

    if (action === "poll") {
      const token = (body.token as string | undefined)?.trim();
      if (!token) return json({ status: "expired" });

      const { data: row } = await admin
        .from("telegram_auth_sessions")
        .select("*")
        .eq("token", token)
        .maybeSingle();

      if (!row || new Date(row.expires_at).getTime() < Date.now()) {
        return json({ status: "expired" });
      }
      if (row.status === "pending") {
        return json({ status: "pending" });
      }
      if (row.status === "conflict") {
        await admin
          .from("telegram_auth_sessions")
          .update({ status: "consumed" })
          .eq("token", token);
        return json({
          status: "conflict",
          error: "Этот Telegram уже привязан к другому аккаунту",
        });
      }
      if (row.mode === "link" && row.status === "approved") {
        await admin
          .from("telegram_auth_sessions")
          .update({ status: "consumed" })
          .eq("token", token);
        return json({ status: "linked" });
      }
      if (row.status === "approved" && row.token_hash) {
        await admin
          .from("telegram_auth_sessions")
          .update({ status: "consumed", token_hash: null })
          .eq("token", token);
        return json({ status: "approved", token_hash: row.token_hash });
      }
      return json({ status: "expired" });
    }

    return json({ error: "Unknown action" }, 400);
  } catch (e) {
    return json({ error: String(e) }, 500);
  }
});
