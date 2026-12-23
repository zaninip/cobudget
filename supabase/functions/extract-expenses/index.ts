// Edge Function: estrae le voci di spesa/entrata da uno screenshot via Claude Vision.
//
// L'immagine arriva in base64, viene inviata a Claude e subito scartata: nessuno
// storage permanente (vedi DATABASE_SCHEMA.md - "Note di design"). La chiave
// ANTHROPIC_API_KEY e' un segreto della Edge Function, mai esposta al client.
//
// Source of truth: questo file nel repo. Per il deploy: incollare nell'editor
// Edge Functions della dashboard Supabase (oppure, in futuro,
// `supabase functions deploy extract-expenses`).

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

// Mappa il "tier" scelto dall'utente in Impostazioni sul modello Claude.
const MODELS: Record<string, string> = {
  standard: "claude-sonnet-4-6",
  performante: "claude-opus-4-8",
};

interface SubcategoryIn {
  id: string;
  name: string;
}
interface CategoryIn {
  id: string;
  name: string;
  subcategories: SubcategoryIn[];
}

interface RawExpense {
  title: string;
  amount: number;
  day: number | null;
  month: number | null;
  year: number | null;
  type: "expense" | "income";
  categoryId: string | null;
  subcategoryId: string | null;
}

// Tolleranza per le voci con data leggermente futura (es. addebiti programmati).
const FUTURE_TOLERANCE_DAYS = 7;

/// Compone la data ISO di una voce. Se lo screenshot non riporta l'anno, la data
/// viene riferita al periodo attuale: anno corrente, oppure l'anno precedente se
/// con l'anno corrente cadrebbe oltre [FUTURE_TOLERANCE_DAYS] giorni nel futuro
/// (es. a gennaio una voce del 28/12 e' di dicembre scorso). La deduzione e'
/// deterministica: non dipende da Claude, che sugli screenshot lunghi tendeva a
/// proporre l'anno precedente.
function buildDate(
  day: number | null,
  month: number | null,
  year: number | null,
  today: Date,
): string | null {
  if (day == null || month == null) return null;
  const valid = (y: number) => {
    const d = new Date(Date.UTC(y, month - 1, day));
    return d.getUTCFullYear() === y && d.getUTCMonth() === month - 1 &&
        d.getUTCDate() === day
      ? d
      : null;
  };

  let date: Date | null;
  if (year != null) {
    date = valid(year < 100 ? 2000 + year : year);
  } else {
    const limit = Date.UTC(
      today.getUTCFullYear(),
      today.getUTCMonth(),
      today.getUTCDate() + FUTURE_TOLERANCE_DAYS,
    );
    const thisYear = today.getUTCFullYear();
    date = valid(thisYear);
    if (date == null || date.getTime() > limit) date = valid(thisYear - 1) ?? date;
  }
  return date ? date.toISOString().slice(0, 10) : null;
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return json({ error: "Metodo non consentito" }, 405);
  }

  let payload: {
    image?: string;
    mediaType?: string;
    modelTier?: string;
    categories?: CategoryIn[];
    apiKey?: string;
  };
  try {
    payload = await req.json();
  } catch {
    return json({ error: "Body JSON non valido" }, 400);
  }

  // Ogni utente deve fornire la propria chiave Anthropic (configurabile nelle
  // Impostazioni dell'app). Nessun fallback lato server: chi non ha la chiave
  // riceve un errore esplicito che lo invita a configurarla.
  const apiKey = payload.apiKey?.trim();
  if (!apiKey) {
    return json(
      { error: "Chiave API Anthropic non configurata. Vai in Impostazioni e inserisci la tua chiave personale." },
      400,
    );
  }

  const { image, mediaType, modelTier, categories } = payload;
  if (!image || !mediaType) {
    return json({ error: "Immagine mancante" }, 400);
  }

  const model = MODELS[modelTier ?? "standard"] ?? MODELS.standard;
  const cats = categories ?? [];

  // Catalogo categorie/sottocategorie offerto a Claude per il suggerimento.
  const categoryCatalog = cats
    .map((c) => {
      const subs = c.subcategories
        .map((s) => `    - ${s.name} (subcategoryId: ${s.id})`)
        .join("\n");
      return `- ${c.name} (categoryId: ${c.id})${subs ? `\n${subs}` : ""}`;
    })
    .join("\n");

  const systemPrompt =
    "Sei un assistente che estrae le voci di spesa ed entrata da uno screenshot " +
    "di un estratto conto, lista movimenti o scontrino. " +
    "Estrai SOLO le righe che rappresentano un movimento di denaro: ignora saldi, " +
    "totali, intestazioni, date di stampa e righe riepilogative. " +
    "Per ogni voce indica: 'title' (descrizione breve), 'amount' (numero positivo, " +
    "punto come separatore decimale), 'day' e 'month' (numeri della data della voce), " +
    "'year' e 'type' ('expense' per le uscite, 'income' per entrate/accrediti). " +
    "Per 'year': indicalo SOLO se l'anno e' scritto esplicitamente nello screenshot " +
    "per quella voce (o nell'intestazione della sua sezione); altrimenti metti null, " +
    "senza dedurlo o indovinarlo. Metti 'day' e 'month' a null SOLO se non riesci a " +
    "leggerli. " +
    "Assegna 'categoryId' e 'subcategoryId' SOLO scegliendo tra gli ID elencati qui " +
    "sotto; se non sei ragionevolmente sicuro lasciali null. Non inventare ID e non " +
    "usare una sottocategoria che non appartenga alla categoria scelta.\n\n" +
    "Categorie disponibili:\n" +
    (categoryCatalog || "(nessuna categoria fornita)");

  // Structured outputs: output JSON garantito e parsabile.
  const schema = {
    type: "object",
    properties: {
      expenses: {
        type: "array",
        items: {
          type: "object",
          properties: {
            title: { type: "string" },
            amount: { type: "number" },
            day: { type: ["integer", "null"] },
            month: { type: ["integer", "null"] },
            year: { type: ["integer", "null"] },
            type: { type: "string", enum: ["expense", "income"] },
            categoryId: { type: ["string", "null"] },
            subcategoryId: { type: ["string", "null"] },
          },
          required: [
            "title",
            "amount",
            "day",
            "month",
            "year",
            "type",
            "categoryId",
            "subcategoryId",
          ],
          additionalProperties: false,
        },
      },
    },
    required: ["expenses"],
    additionalProperties: false,
  };

  const anthropicReq = {
    model,
    // Margine ampio: gli screenshot lunghi producono molte voci (ognuna con due UUID).
    max_tokens: 16000,
    system: systemPrompt,
    output_config: { format: { type: "json_schema", schema } },
    messages: [
      {
        role: "user",
        content: [
          {
            type: "image",
            source: { type: "base64", media_type: mediaType, data: image },
          },
          {
            type: "text",
            text: "Estrai tutte le voci di spesa/entrata da questa immagine seguendo le istruzioni.",
          },
        ],
      },
    ],
  };

  let res: Response;
  try {
    res = await fetch("https://api.anthropic.com/v1/messages", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "x-api-key": apiKey,
        "anthropic-version": "2023-06-01",
      },
      body: JSON.stringify(anthropicReq),
    });
  } catch (e) {
    return json({ error: `Errore di rete verso Claude: ${e}` }, 502);
  }

  if (!res.ok) {
    const detail = await res.text();
    return json({ error: `Claude API ${res.status}: ${detail}` }, 502);
  }

  const data = await res.json();
  if (data.stop_reason === "max_tokens") {
    return json(
      { error: "Screenshot con troppe voci: dividilo in due immagini più corte e riprova." },
      502,
    );
  }
  if (data.stop_reason === "refusal") {
    return json({ error: "Claude ha rifiutato di elaborare l'immagine." }, 502);
  }
  const textBlock = (data.content ?? []).find(
    (b: { type?: string }) => b.type === "text",
  );
  if (!textBlock?.text) {
    return json({ error: "Risposta di Claude senza contenuto testuale" }, 502);
  }

  let parsed: { expenses?: RawExpense[] };
  try {
    parsed = JSON.parse(textBlock.text);
  } catch {
    return json({ error: "Output di Claude non in formato JSON valido" }, 502);
  }

  // Contratto verso l'app invariato: ogni voce ha 'date' ISO (o null).
  const today = new Date();
  const expenses = (parsed.expenses ?? []).map(({ day, month, year, ...rest }) => ({
    ...rest,
    date: buildDate(day, month, year, today),
  }));

  return json({ expenses });
});
