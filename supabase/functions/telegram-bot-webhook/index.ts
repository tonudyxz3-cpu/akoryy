import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

async function sendTelegram(botToken: string, chatId: number, text: string) {
  await fetch(`https://api.telegram.org/bot${botToken}/sendMessage`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ chat_id: chatId, text }),
  });
}

function sanitizeUsername(raw: string | undefined, tgId: number): string {
  const cleaned = (raw ?? "")
    .replace(/[^A-Za-z0-9_.]/g, "")
    .slice(0, 20);
  if (cleaned.length >= 3) return cleaned;
  return `tg_${tgId}`.slice(0, 24);
}

Deno.serve(async (req: Request) => {
  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const admin = createClient(supabaseUrl, serviceKey);

    const { data: webhookSecret } = await admin.rpc("_get_server_secret", {
      p_key: "telegram_webhook_secret",
    });
    const headerSecret = req.headers.get("x-telegram-bot-api-secret-token");
    if (webhookSecret && headerSecret !== webhookSecret) {
      return new Response("Forbidden", { status: 403 });
    }

    const { data: botToken } = await admin.rpc("_get_server_secret", {
      p_key: "telegram_bot_token",
    });
    if (!botToken) return new Response("OK");

    const update = await req.json().catch(() => null);
    const msg = update?.message;
    const text = (msg?.text as string | undefined)?.trim() ?? "";
    const from = msg?.from;
    const chatId = msg?.chat?.id as number | undefined;

    if (!from || !chatId) return new Response("OK");

    const isAuthStart = text.startsWith("/start auth_");
    const isLinkStart = text.startsWith("/start link_");

    if (!isAuthStart && !isLinkStart) {
      if (text.startsWith("/start")) {
        await sendTelegram(
          botToken,
          chatId,
          "Привет! Нажми «Войти через Telegram» или «Привязать Telegram» в приложении akoryy.",
        );
      }
      return new Response("OK");
    }

    const token = text
      .replace(isLinkStart ? "/start link_" : "/start auth_", "")
      .trim();
    const { data: session } = await admin
      .from("telegram_auth_sessions")
      .select("*")
      .eq("token", token)
      .maybeSingle();

    if (
      !session ||
      session.status !== "pending" ||
      new Date(session.expires_at).getTime() < Date.now()
    ) {
      await sendTelegram(
        botToken,
        chatId,
        "Ссылка устарела. Запусти вход или привязку в приложении akoryy ещё раз.",
      );
      return new Response("OK");
    }

    const tgId = Number(from.id);
    const tgUsername = from.username as string | undefined;

    // Handle linking Telegram to an existing email/password account
    if (isLinkStart || session.mode === "link") {
      const targetUserId = session.user_id as string | null;
      if (!targetUserId) {
        await sendTelegram(
          botToken,
          chatId,
          "Не удалось определить аккаунт для привязки. Попробуй снова.",
        );
        return new Response("OK");
      }

      const { data: owner } = await admin
        .from("profiles")
        .select("id")
        .eq("telegram_id", tgId)
        .maybeSingle();

      if (owner?.id && owner.id !== targetUserId) {
        await admin
          .from("telegram_auth_sessions")
          .update({ status: "conflict", telegram_id: tgId })
          .eq("token", token);
        await sendTelegram(
          botToken,
          chatId,
          "⚠️ Этот Telegram уже привязан к другому аккаунту akoryy.",
        );
        return new Response("OK");
      }

      const { error: linkUpdateErr } = await admin
        .from("profiles")
        .update({
          telegram_id: tgId,
          telegram_username: tgUsername ?? null,
        })
        .eq("id", targetUserId);

      if (linkUpdateErr) {
        await sendTelegram(
          botToken,
          chatId,
          "Не удалось привязать Telegram. Попробуй позже.",
        );
        return new Response("OK");
      }

      await admin
        .from("telegram_auth_sessions")
        .update({ status: "approved", telegram_id: tgId })
        .eq("token", token);

      await sendTelegram(
        botToken,
        chatId,
        "✅ Telegram успешно привязан к вашему аккаунту akoryy! Вернись в приложение.",
      );
      return new Response("OK");
    }

    // 1. Find existing profile by telegram_id
    let userId: string | null = null;
    let email: string | null = null;

    const { data: existingProfile } = await admin
      .from("profiles")
      .select("id")
      .eq("telegram_id", tgId)
      .maybeSingle();

    if (existingProfile?.id) {
      userId = existingProfile.id;
      const { data: userRes } = await admin.auth.admin.getUserById(userId);
      email = userRes.user?.email ?? null;
    }

    // 2. If not linked yet, create a new Supabase Auth user + profile
    if (!userId || !email) {
      email = `tg_${tgId}@tg.akoryy.app`;
      let candidate = sanitizeUsername(tgUsername, tgId);

      // Ensure username is unique
      const { data: taken } = await admin
        .from("profiles")
        .select("id")
        .ilike("username", candidate)
        .maybeSingle();
      if (taken) {
        const suffix = String(tgId).slice(-4);
        candidate = `${candidate.slice(0, 19)}_${suffix}`;
      }

      const { data: created, error: createErr } =
        await admin.auth.admin.createUser({
          email,
          email_confirm: true,
          user_metadata: {
            username: candidate,
            telegram_id: tgId,
          },
        });

      if (createErr || !created.user) {
        // Fallback if email already existed in auth.users
        const { data: list } = await admin.auth.admin.listUsers();
        const found = list?.users?.find(
          (u) => u.email?.toLowerCase() === email!.toLowerCase(),
        );
        if (!found) {
          await sendTelegram(
            botToken,
            chatId,
            "Не удалось создать аккаунт. Попробуй ещё раз.",
          );
          return new Response("OK");
        }
        userId = found.id;
      } else {
        userId = created.user.id;
      }

      await admin
        .from("profiles")
        .update({
          telegram_id: tgId,
          telegram_username: tgUsername ?? null,
        })
        .eq("id", userId);
    }

    // 3. Generate one-time magiclink token_hash for instant Flutter login
    const { data: linkData, error: linkErr } =
      await admin.auth.admin.generateLink({
        type: "magiclink",
        email,
      });

    const hashedToken = linkData?.properties?.hashed_token;
    if (linkErr || !hashedToken) {
      await sendTelegram(
        botToken,
        chatId,
        "Ошибка генерации сессии. Попробуй ещё раз.",
      );
      return new Response("OK");
    }

    await admin
      .from("telegram_auth_sessions")
      .update({
        status: "approved",
        telegram_id: tgId,
        user_id: userId,
        token_hash: hashedToken,
      })
      .eq("token", token);

    await sendTelegram(
      botToken,
      chatId,
      "✅ Вход в akoryy подтверждён! Вернись в приложение.",
    );

    return new Response("OK");
  } catch (e) {
    console.error("telegram-bot-webhook error:", e);
    return new Response("OK");
  }
});
