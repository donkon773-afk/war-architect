"use strict";

/* Australia 2038 strategic advisor: A38_out (written by A38_fnc_llmTick) -> model -> A38_in.
 * The model only chooses one of the offensive options the command offered, or NONE, and writes a
 * short HQ report. The game validates the choice again and keeps every force-ratio rule; without
 * this bridge the war runs on the normal AI.
 * Config: bridge/neroai3.config.json (transport.iniFolder, lmStudio) with optional overrides
 *   "a38": { "lm": { ...lmStudio fields... }, "pollMs": 1000 }
 * The INIDBI2 folder may be overridden with A38_INI_FOLDER.
 *   node bridge/a38-advisor.js [--config path] */

const fs = require("node:fs");
const path = require("node:path");
const { appendEntry, dbPath } = require("./server");
const { parseIniEntries } = require("./protocol");
const { requestJson } = require("./lm-studio");
const { createRadioAdvisor } = require("./a38-radio");

const SIDES = ["Западная коалиция (правительство Австралии и союзники)", "Восточная коалиция (Китай, Россия, Иран, Такистан, Ардистан)", "австралийские сепаратисты"];

function validateRequest(id, envelope) {
  if (!Array.isArray(envelope) || envelope[0] !== "request" || !Array.isArray(envelope[1])) return null;
  const [version, requestId, side, candidates, intensity, reserve, time] = envelope[1];
  if (version !== 1 || requestId !== id || ![0, 1, 2].includes(side) || !Array.isArray(candidates) || candidates.length === 0) return null;
  const options = candidates.filter(c => Array.isArray(c) && typeof c[0] === "string").map(([sector, name, value, enemy, own]) => ({ sector, name: String(name), value: Number(value), enemy: Number(enemy), own: Number(own) }));
  if (options.length === 0) return null;
  return { id, side, options, intensity: Number(intensity), reserve: Number(reserve), time: Number(time) };
}

function buildMessages(request) {
  const lines = request.options.map(o => `- ${o.sector} (${o.name}): ценность ${o.value}, оценка сил противника ${o.enemy}, своих сил у границы ${o.own}`);
  return [
    { role: "system", content: "Ты — начальник штаба стороны в военной симуляции. Выбери одно направление наступления из списка или NONE, если наступать нельзя. Учитывай соотношение сил: не выбирай цель, где своих сил меньше чем в полтора раза больше оценки противника. Ответь JSON {\"choice\": \"ID или NONE\", \"report\": \"донесение на русском, до 200 символов\"}." },
    { role: "user", content: `Сторона: ${SIDES[request.side]}. Интенсивность войны ${request.intensity} из 4. Резерв ${request.reserve} человек. Время кампании ${Math.round(request.time / 3600)} ч.\nВарианты:\n${lines.join("\n")}` },
  ];
}

function responseSchema(request) {
  return { name: "a38_advice", strict: true, schema: { type: "object", additionalProperties: false, required: ["choice", "report"], properties: { choice: { type: "string", enum: [...request.options.map(o => o.sector), "NONE"] }, report: { type: "string", maxLength: 240 } } } };
}

function parseReply(text, request) {
  let data;
  try { data = JSON.parse(String(text).replace(/^```(?:json)?\s*|\s*```$/g, "")); } catch { return { choice: "NONE", report: "" }; }
  if (!data || typeof data !== "object" || Array.isArray(data)) return { choice: "NONE", report: "" };
  const allowed = new Set(request.options.map(o => o.sector));
  const choice = typeof data.choice === "string" && allowed.has(data.choice) ? data.choice : "NONE";
  const report = typeof data.report === "string" ? data.report.replace(/["\r\n]+/g, " ").trim().slice(0, 240) : "";
  return { choice, report };
}

async function complete(profile, request) {
  const endpoint = `${String(profile.baseUrl).replace(/\/+$/, "")}/chat/completions`;
  const payload = { model: profile.model, messages: buildMessages(request), stream: false, temperature: profile.temperature ?? 0.4, max_tokens: profile.maxTokens || 300 };
  if (profile.structuredOutput !== false) payload.response_format = { type: "json_schema", json_schema: responseSchema(request) };
  if (profile.extraBody && typeof profile.extraBody === "object") for (const [k, v] of Object.entries(profile.extraBody)) if (!["model", "messages", "stream", "response_format"].includes(k)) payload[k] = v;
  const response = await requestJson(endpoint, { Authorization: `Bearer ${profile.apiKey || "lm-studio"}` }, payload, profile.timeoutMs || 90000);
  const content = response && response.choices && response.choices[0] && response.choices[0].message && response.choices[0].message.content;
  if (typeof content !== "string") throw new Error("Model reply has no message content");
  return content;
}

function createAdvisor({ config, completion = complete, log = () => {} }) {
  const outbox = dbPath(config, "A38_out"), inbox = dbPath(config, "A38_in");
  const handled = new Set();
  const profile = { ...config.lmStudio, ...((config.a38 && config.a38.lm) || {}) };
  async function poll() {
    let entries;
    try { entries = parseIniEntries(await fs.promises.readFile(outbox, "utf8"), "A38_out"); } catch (error) { if (error.code === "ENOENT") return 0; throw error; }
    let started = 0;
    for (const [id, envelope] of entries) {
      if (handled.has(id)) continue;
      handled.add(id);
      const request = validateRequest(id, envelope);
      if (!request) { log("rejected request", id); continue; }
      started++;
      Promise.resolve().then(() => completion(profile, request)).then(text => parseReply(text, request)).catch(error => {
        log("model error", `${id}: ${error.message}`);
        return { choice: "NONE", report: "" };
      }).then(async ({ choice, report }) => {
        await appendEntry(inbox, "A38_in", id, ["response", [1, id, choice, report]]);
        log("answered", `${id} ${choice}`);
      }).catch(error => {
        handled.delete(id);
        log("response write failed", `${id}: ${error.message}`);
      });
    }
    return started;
  }
  return { poll, handled };
}

if (require.main === module) {
  const configPath = process.argv.includes("--config") ? process.argv[process.argv.indexOf("--config") + 1] : path.join(__dirname, "neroai3.config.json");
  const config = JSON.parse(fs.readFileSync(configPath, "utf8").replace(/^﻿/, ""));
  config.transport = { ...(config.transport || {}) };
  if (process.env.A38_INI_FOLDER) config.transport.iniFolder = process.env.A38_INI_FOLDER;
  if (!config.transport.iniFolder) throw new Error("Set transport.iniFolder (or A38_INI_FOLDER) to the INIDBI2 db folder");
  const log = (what, detail) => console.log(new Date().toISOString(), what, detail || "");
  const advisor = createAdvisor({ config, log });
  const radio = createRadioAdvisor({ config, log });
  console.log("A38 advisor polling", dbPath(config, "A38_out"));
  setInterval(() => {
    advisor.poll().catch(error => console.error("poll failed", error.message));
    radio.poll().catch(error => console.error("radio poll failed", error.message));
  }, config.a38?.pollMs || 1000);
}

module.exports = { validateRequest, buildMessages, responseSchema, parseReply, createAdvisor };
