// Fortnite Gamer : création sécuritaire de comptes modérateurs.
// À déployer dans Supabase > Edge Functions avec le nom exact :
// manage-moderators
//
// Cette fonction vérifie que la personne connectée est administratrice
// avant de créer ou de réactiver un compte modérateur. La clé secrète
// reste dans Supabase et n'est jamais envoyée au navigateur.

import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "https://fornite-gamer.github.io",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function jsonResponse(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function readKeyFromJson(value: string | undefined) {
  if (!value) return "";
  try {
    const parsed = JSON.parse(value);
    if (parsed && typeof parsed === "object") {
      return String(parsed.default || Object.values(parsed)[0] || "");
    }
  } catch {
    return "";
  }
  return "";
}

function getSecretKey() {
  // Les nouvelles clés secrètes passent avant l'ancienne clé service_role,
  // qui peut encore exister dans l'environnement même si elle est désactivée.
  return (
    readKeyFromJson(Deno.env.get("SUPABASE_SECRET_KEYS")) ||
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ||
    ""
  );
}

function getPublishableKey() {
  return (
    readKeyFromJson(Deno.env.get("SUPABASE_PUBLISHABLE_KEYS")) ||
    Deno.env.get("SUPABASE_ANON_KEY") ||
    ""
  );
}

function createApiKeyFetch(apiKey: string) {
  // Les nouvelles clés sb_secret_ ne sont pas des JWT. Elles doivent
  // partir seulement dans l'en-tête apikey, jamais dans Authorization.
  // supabase-js ajoute parfois la clé comme Bearer; on retire cet
  // en-tête avant l'appel à Supabase.
  return async (input: RequestInfo | URL, init?: RequestInit) => {
    const headers = new Headers(
      init?.headers ||
        (input instanceof Request ? input.headers : undefined),
    );
    if (headers.get("Authorization") === `Bearer ${apiKey}`) {
      headers.delete("Authorization");
    }
    headers.set("apikey", apiKey);
    return fetch(input, { ...init, headers });
  };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return jsonResponse({ error: "Méthode non permise." }, 405);
  }

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL") || "";
    const secretKey = getSecretKey();
    if (!supabaseUrl || !secretKey) {
      return jsonResponse(
        { error: "La fonction Supabase n'est pas complètement configurée." },
        500,
      );
    }

    const authorization = req.headers.get("Authorization") || "";
    const token = authorization.replace(/^Bearer\s+/i, "").trim();
    if (!token) {
      return jsonResponse({ error: "Connexion administrateur requise." }, 401);
    }

    const adminClient = createClient(supabaseUrl, secretKey, {
      auth: { persistSession: false, autoRefreshToken: false },
      global: { fetch: createApiKeyFetch(secretKey) },
    });

    // Vérifier la personne connectée avec son propre jeton et la clé
    // publique : les règles RLS laissent chaque membre de l'équipe lire
    // son propre profil, donc le rôle admin est confirmé sans dépendre
    // de la clé secrète pour cette étape.
    const publishableKey = getPublishableKey();
    const callerClient = publishableKey
      ? createClient(supabaseUrl, publishableKey, {
          auth: { persistSession: false, autoRefreshToken: false },
          global: { headers: { Authorization: `Bearer ${token}` } },
        })
      : adminClient;

    const {
      data: { user: caller },
      error: callerError,
    } = await callerClient.auth.getUser(token);

    if (callerError || !caller) {
      return jsonResponse({ error: "Session administrateur invalide." }, 401);
    }

    const { data: callerProfile, error: callerProfileError } =
      await callerClient
        .from("profiles")
        .select("role")
        .eq("id", caller.id)
        .maybeSingle();

    if (callerProfileError || callerProfile?.role !== "admin") {
      return jsonResponse(
        { error: "Seul l'administrateur peut ajouter un modérateur." },
        403,
      );
    }

    const body = await req.json().catch(() => null);
    const displayName = String(body?.display_name || "").trim();
    const email = String(body?.email || "").trim().toLowerCase();
    const password = String(body?.password || "");

    if (displayName.length < 2 || displayName.length > 60) {
      return jsonResponse(
        { error: "Le nom ou pseudo doit contenir entre 2 et 60 caractères." },
        400,
      );
    }
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || email.length > 120) {
      return jsonResponse({ error: "Le courriel n'est pas valide." }, 400);
    }
    if (password.length < 10 || password.length > 72) {
      return jsonResponse(
        {
          error:
            "Le mot de passe temporaire doit contenir entre 10 et 72 caractères.",
        },
        400,
      );
    }
    if (caller.email && email === caller.email.toLowerCase()) {
      return jsonResponse(
        { error: "Tu es déjà l'administrateur du site." },
        400,
      );
    }

    // L'administrateur connecté peut déjà lire et gérer les profils
    // grâce aux règles RLS; on utilise donc son client pour les profils.
    // La clé secrète sert seulement aux opérations Auth admin.
    const profileClient = publishableKey ? callerClient : adminClient;
    const emailPattern = email.replace(/[\\%_]/g, "\\$&");
    const { data: existingProfile, error: existingProfileError } =
      await profileClient
        .from("profiles")
        .select("id,email,display_name,role")
        .ilike("email", emailPattern)
        .maybeSingle();

    if (existingProfileError) {
      console.error(
        "manage-moderators existingProfileError",
        existingProfileError.code,
        existingProfileError.message,
      );
      return jsonResponse(
        { error: "Impossible de vérifier les comptes de l'équipe." },
        500,
      );
    }
    if (existingProfile?.role === "admin") {
      return jsonResponse(
        { error: "Ce courriel appartient déjà à un administrateur." },
        400,
      );
    }
    if (existingProfile?.role === "moderator") {
      return jsonResponse(
        { error: "Ce courriel est déjà celui d'un modérateur." },
        400,
      );
    }

    // Si le compte existe déjà sans rôle (par exemple après un retrait
    // d'accès), on le réactive avec le nouveau mot de passe temporaire.
    const { data: usersData, error: listError } =
      await adminClient.auth.admin.listUsers({ page: 1, perPage: 1000 });
    if (listError) {
      console.error(
        "manage-moderators listUsersError",
        listError.code,
        listError.message,
      );
      return jsonResponse(
        { error: "Impossible de vérifier les comptes existants." },
        500,
      );
    }

    let moderatorUser = usersData.users.find(
      (user) => user.email?.toLowerCase() === email,
    );
    let createdUser = false;

    if (moderatorUser) {
      const { data: updatedData, error: updateError } =
        await adminClient.auth.admin.updateUserById(moderatorUser.id, {
          password,
          email_confirm: true,
          user_metadata: { display_name: displayName },
        });
      if (updateError || !updatedData.user) {
        console.error(
          "manage-moderators updateUserError",
          updateError?.code,
          updateError?.message,
        );
        return jsonResponse(
          { error: "Le compte existant n'a pas pu être réactivé." },
          500,
        );
      }
      moderatorUser = updatedData.user;
    } else {
      const { data: createdData, error: createError } =
        await adminClient.auth.admin.createUser({
          email,
          password,
          email_confirm: true,
          user_metadata: { display_name: displayName },
        });
      if (createError || !createdData.user) {
        console.error(
          "manage-moderators createUserError",
          createError?.code,
          createError?.message,
        );
        return jsonResponse(
          {
            error:
              "Le compte modérateur n'a pas pu être créé. Vérifie le courriel et réessaie.",
          },
          400,
        );
      }
      moderatorUser = createdData.user;
      createdUser = true;
    }

    const { error: profileError } = await profileClient.from("profiles").upsert(
      {
        id: moderatorUser.id,
        email,
        display_name: displayName,
        role: "moderator",
      },
      { onConflict: "id" },
    );

    if (profileError) {
      console.error(
        "manage-moderators profileError",
        profileError.code,
        profileError.message,
      );
      if (createdUser) {
        await adminClient.auth.admin.deleteUser(moderatorUser.id);
      }
      return jsonResponse(
        { error: "Le rôle modérateur n'a pas pu être assigné." },
        500,
      );
    }

    return jsonResponse({
      ok: true,
      moderator: {
        id: moderatorUser.id,
        email,
        display_name: displayName,
        role: "moderator",
      },
      reactivated: !createdUser,
    });
  } catch {
    return jsonResponse(
      { error: "Une erreur est survenue pendant l'ajout du modérateur." },
      500,
    );
  }
});
