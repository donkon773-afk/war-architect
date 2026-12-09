"use strict";

const fs = require("node:fs");
const path = require("node:path");

const TIERS = Object.freeze(["STRATEGIC", "TACTICAL", "REACTIVE"]);
const TOP_LEVEL_KEYS = new Set(["enabled", "transport", "models", "limits", "logging"]);

function fail(code) { throw Object.assign(new Error(code), { code }); }
function object(value, code) { if (!value || typeof value !== "object" || Array.isArray(value)) fail(code); return value; }
function onlyKeys(value, allowed, code) { if (Object.keys(value).some(key => !allowed.has(key))) fail(code); }
function int(value, min, max, code) { if (!Number.isInteger(value) || value < min || value > max) fail(code); return value; }

function validateModel(value, tier) {
  object(value, `invalid_${tier.toLowerCase()}_model`);
  onlyKeys(value, new Set(["baseUrl", "model", "apiKey", "maxTokens"]), `invalid_${tier.toLowerCase()}_model`);
  if (typeof value.baseUrl !== "string" || value.baseUrl.length > 2048) fail(`invalid_${tier.toLowerCase()}_base_url`);
  let url;
  try { url = new URL(value.baseUrl); } catch (_) { fail(`invalid_${tier.toLowerCase()}_base_url`); }
  if (!(["http:", "https:"].includes(url.protocol)) || url.username || url.password || url.hash) fail(`invalid_${tier.toLowerCase()}_base_url`);
  if (typeof value.model !== "string" || !/^[A-Za-z0-9][A-Za-z0-9._:/-]{0,127}$/.test(value.model)) fail(`invalid_${tier.toLowerCase()}_model_id`);
  if (value.apiKey !== undefined && value.apiKey !== null && (typeof value.apiKey !== "string" || value.apiKey.length > 4096 || /[\r\n\u0000]/.test(value.apiKey))) fail(`invalid_${tier.toLowerCase()}_credential`);
  const maxTokens = value.maxTokens === undefined ? 512 : int(value.maxTokens, 1, 4096, `invalid_${tier.toLowerCase()}_max_tokens`);
  return { baseUrl: value.baseUrl.replace(/\/$/, ""), model: value.model, apiKey: value.apiKey || undefined, maxTokens };
}

function validateA3UEConfig(input) {
  const config = object(input, "invalid_config");
  onlyKeys(config, TOP_LEVEL_KEYS, "unknown_config_key");
  if (config.enabled !== true) return { enabled: false };
  object(config.transport, "invalid_transport");
  onlyKeys(config.transport, new Set(["iniFolder", "pollMs"]), "invalid_transport");
  if (typeof config.transport.iniFolder !== "string" || !path.isAbsolute(config.transport.iniFolder) || /[\r\n\u0000]/.test(config.transport.iniFolder)) fail("invalid_ini_folder");
  const pollMs = int(config.transport.pollMs, 50, 5000, "invalid_poll_ms");
  object(config.models, "invalid_models");
  onlyKeys(config.models, new Set(TIERS), "invalid_models");
  const models = Object.fromEntries(TIERS.map(tier => [tier, validateModel(config.models[tier], tier)]));

  const rawLimits = config.limits === undefined ? {} : object(config.limits, "invalid_limits");
  onlyKeys(rawLimits, new Set(["maxPending", "deadlineMs", "writeReserveMs", "maxHandled"]), "invalid_limits");
  const limits = {
    maxPending: int(rawLimits.maxPending === undefined ? 3 : rawLimits.maxPending, 1, 8, "invalid_max_pending"),
    deadlineMs: int(rawLimits.deadlineMs === undefined ? 30000 : rawLimits.deadlineMs, 1000, 120000, "invalid_deadline_ms"),
    writeReserveMs: int(rawLimits.writeReserveMs === undefined ? 1500 : rawLimits.writeReserveMs, 100, 119999, "invalid_write_reserve_ms"),
    maxHandled: int(rawLimits.maxHandled === undefined ? 1024 : rawLimits.maxHandled, 1, 4096, "invalid_max_handled")
  };
  if (limits.writeReserveMs >= limits.deadlineMs) fail("invalid_write_reserve_ms");

  const rawLogging = config.logging === undefined ? {} : object(config.logging, "invalid_logging");
  onlyKeys(rawLogging, new Set(["enabled", "maxEventsPerMinute"]), "invalid_logging");
  if (rawLogging.enabled !== undefined && typeof rawLogging.enabled !== "boolean") fail("invalid_logging_enabled");
  const logging = {
    enabled: rawLogging.enabled === true,
    maxEventsPerMinute: int(rawLogging.maxEventsPerMinute === undefined ? 60 : rawLogging.maxEventsPerMinute, 0, 600, "invalid_log_rate")
  };
  return { enabled: true, transport: { iniFolder: path.resolve(config.transport.iniFolder), pollMs }, models, limits, logging };
}

async function loadA3UEConfig({ env = process.env, readFile = file => fs.promises.readFile(file, "utf8"), stat = file => fs.promises.lstat(file) } = {}) {
  const configuredPath = env.WA_A3UE_CONFIG;
  if (typeof configuredPath !== "string" || !configuredPath.trim()) return { enabled: false, sourcePath: null };
  const configPath = path.resolve(configuredPath);
  const fileInfo = await stat(configPath);
  if (!fileInfo.isFile() || fileInfo.isSymbolicLink()) fail("invalid_config_file");
  let parsed;
  try { parsed = JSON.parse(await readFile(configPath)); }
  catch (_) { fail("invalid_config_json"); }
  const config = validateA3UEConfig(parsed);
  return { ...config, sourcePath: config.enabled ? configPath : null };
}

module.exports = { TIERS, loadA3UEConfig, validateA3UEConfig };
