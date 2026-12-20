// AI doubt help for the Energy Auditor app (full course).
// The learner asks about the card on screen; the Anthropic key stays here.
//
// POST (user JWT required)
//   { cardId, topic, prompt, answer, explain, steps[], question, lang }
//     -> { answer, id }       checks the course and the daily limit first
//   { report: id }            -> { ok: true }  flags an answer for review
//
// Secrets: ANTHROPIC_API_KEY.
// SUPABASE_URL / SUPABASE_ANON_KEY / SUPABASE_SERVICE_ROLE_KEY are built in.
import Anthropic from "npm:@anthropic-ai/sdk";
import { createClient } from "npm:@supabase/supabase-js@2.45.4";

const DAILY_LIMIT = 30;

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
}

function text(v: unknown, max: number) {
  return typeof v === "string" ? v.trim().slice(0, max) : "";
}

const SYSTEM = `You are a patient tutor for the BEE National Certification Examination for Energy Managers and Energy Auditors (India).
A learner is studying one study card and has a doubt about it.
- Answer only the doubt, using the card as the base. Keep to the BEE syllabus and Indian units and practice.
- Be short and plain: at most about 150 words, short sentences, no headings.
- For a numerical, show the working one line at a time with units.
- If the card itself looks wrong, say so gently and give the correct point.
- If the doubt is not about energy management or this exam, say you can only help with the course.
- Never invent BEE rules, figures or past-paper facts. If you are not sure, say so.`;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "POST only" }, 405);

  const url = Deno.env.get("SUPABASE_URL")!;
  const userClient = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } },
  });
  const { data: { user } } = await userClient.auth.getUser();
  if (!user) return json({ error: "Sign in first" }, 401);

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "Bad request" }, 400);
  }
  const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

  if (body.report !== undefined) {
    const id = Number(body.report);
    if (!Number.isSafeInteger(id) || id <= 0) return json({ error: "Bad request" }, 400);
    await admin.rpc("em_ai_report", { p_user: user.id, p_id: id });
    return json({ ok: true });
  }

  const question = text(body.question, 500);
  if (question.length < 2) return json({ error: "Type your doubt first." }, 400);
  const key = Deno.env.get("ANTHROPIC_API_KEY");
  if (!key) return json({ error: "AI help is not set up yet." }, 503);

  const { data: id, error } = await admin.rpc("em_ai_begin", {
    p_user: user.id,
    p_card: text(body.cardId, 80),
    p_question: question,
    p_limit: DAILY_LIMIT,
  });
  if (error) {
    return json({ error: error.code === "P0001" ? error.message : "AI help is busy. Try again soon." }, error.code === "P0001" ? 403 : 500);
  }

  const steps = Array.isArray(body.steps) ? body.steps.slice(0, 12).map((s) => text(s, 300)).filter(Boolean) : [];
  const card = [
    `Topic: ${text(body.topic, 120)}`,
    `Card: ${text(body.prompt, 1200)}`,
    `Answer: ${text(body.answer, 800)}`,
    body.explain ? `Why: ${text(body.explain, 1200)}` : "",
    steps.length ? `Steps:\n${steps.map((s, i) => `${i + 1}. ${s}`).join("\n")}` : "",
  ].filter(Boolean).join("\n");
  const lang = body.lang === "ml"
    ? "Reply in simple Malayalam, keeping technical terms and units in English."
    : "Reply in simple English.";

  const client = new Anthropic({ apiKey: key });
  let answer: string;
  try {
    const res = await client.beta.messages.create({
      model: "claude-opus-5-5",
      max_tokens: 2000,
      betas: ["server-side-fallback-2026-07-01"],
      fallbacks: "default",
      output_config: { effort: "low" },
      system: SYSTEM,
      messages: [{
        role: "user",
        content: `<card>\n${card}\n</card>\n\n<doubt>\n${question}\n</doubt>\n\n${lang}`,
      }],
    });
    answer = res.stop_reason === "refusal"
      ? "Sorry, I can't help with that one. Please ask about the card."
      : res.content.flatMap((b) => (b.type === "text" ? [b.text] : [])).join("").trim();
  } catch {
    return json({ error: "AI help is busy. Try again soon." }, 502);
  }
  if (!answer) return json({ error: "AI help is busy. Try again soon." }, 502);

  await admin.rpc("em_ai_finish", { p_id: id, p_answer: answer });
  return json({ answer, id });
});
