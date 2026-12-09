"use strict";

/* Provider for OpenCode's free models (profile.provider === "opencode").
 *
 * OpenCode's free chat models are not reachable through a plain API; they answer only through the
 * OpenCode client. So the bridge runs `opencode-cli run` as a child process per request:
 *   - stdin is closed ("ignore"): the CLI waits for EOF on an open stdin pipe and would hang forever;
 *   - a private HOME (and XDG dirs) isolates it from the user's OpenCode: no global MCP servers or
 *     instructions, and the sessions it creates go to a private database, not the user's desktop app;
 *   - a private config denies the edit, bash and web tools, so a free model can only produce text;
 *   - --standalone starts a private server that exits with the call (no background service is left over).
 * The prompt asks for the JSON object only; the bridge validates the answer like any other. */

const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const cp = require("node:child_process");

const PRIVATE_CONFIG = Object.freeze({ permission: { edit: "deny", bash: "deny", webfetch: "deny" } });
const MAX_OUTPUT_BYTES = 4 * 1024 * 1024;

/* The newest installed OpenCode Desktop CLI, e.g. %APPDATA%\ai.opencode.desktop\cli\2.1.4-x64\opencode-cli.exe. */
function findOpencodeCli(env = process.env, fsImpl = fs) {
  const appData = env.APPDATA || (env.USERPROFILE ? path.join(env.USERPROFILE, "AppData", "Roaming") : "");
  if (!appData) return null;
  const root = path.join(appData, "ai.opencode.desktop", "cli");
  let versions = [];
  try { versions = fsImpl.readdirSync(root); } catch (_) { return null; }
  const key = name => (name.match(/\d+/g) || []).slice(0, 3).map(Number);
  const compare = (a, b) => { const x = key(a), y = key(b); for (let i = 0; i < 3; i++) if ((x[i] || 0) !== (y[i] || 0)) return (x[i] || 0) - (y[i] || 0); return 0; };
  for (const version of versions.sort(compare).reverse()) {
    for (const exe of ["opencode-cli.exe", "opencode-cli"]) {
      const candidate = path.join(root, version, exe);
      if (fsImpl.existsSync(candidate)) return candidate;
    }
  }
  return null;
}

function defaultHome() { return path.join(os.tmpdir(), "wa-nero-opencode"); }

/* Creates the private HOME with the deny-tools config (idempotent). */
function prepareHome(home) {
  const configDir = path.join(home, ".config", "opencode");
  fs.mkdirSync(configDir, { recursive: true });
  fs.mkdirSync(path.join(home, ".local", "share"), { recursive: true });
  const file = path.join(configDir, "opencode.json");
  const text = JSON.stringify(PRIVATE_CONFIG);
  if (!fs.existsSync(file) || fs.readFileSync(file, "utf8") !== text) fs.writeFileSync(file, text);
  return home;
}

/* Only what the CLI needs to start; no API keys or user variables are handed to it. */
function privateEnv(home, base = process.env) {
  const pick = {};
  for (const name of ["PATH", "Path", "SystemRoot", "SYSTEMROOT", "windir", "TEMP", "TMP", "COMSPEC", "PATHEXT", "USERNAME", "PROCESSOR_ARCHITECTURE", "NUMBER_OF_PROCESSORS", "OS"]) if (base[name] !== undefined) pick[name] = base[name];
  return {
    ...pick, HOME: home, USERPROFILE: home,
    XDG_CONFIG_HOME: path.join(home, ".config"), XDG_DATA_HOME: path.join(home, ".local", "share"),
    XDG_STATE_HOME: path.join(home, ".local", "state"), XDG_CACHE_HOME: path.join(home, ".cache")
  };
}

/* One prompt for a model that gets no system message and no structured output. */
function flattenMessages(messages, schemaHint) {
  const system = messages.filter(m => m.role === "system").map(m => m.content).join("\n\n");
  const user = messages.filter(m => m.role !== "system").map(m => m.content).join("\n\n");
  return `${system}\n\n---\n\n${user}\n\nAnswer now with ONLY the JSON object, no commentary, no code fences and no tools. ${schemaHint}`;
}

const SCHEMA_HINT = 'Schema: {"version":2,"summary":string,"directives":[{"type":string,"target":string,"weight":integer,"role":string,"share":integer,"ttl":integer}]} (use "" and 0 for unused fields).';

function killTree(child) {
  if (!child || child.exitCode !== null) return;
  if (process.platform === "win32") { try { cp.spawnSync("taskkill", ["/PID", String(child.pid), "/T", "/F"], { windowsHide: true, timeout: 5000 }); } catch (_) {} }
  try { child.kill(); } catch (_) {}
}

/* Runs one request. Resolves with the model's text, rejects on timeout, a provider error or no text. */
function runOpencode({ cli, cliArgs = [], model, prompt, timeoutMs = 60000, home = defaultHome(), spawn = cp.spawn, env = process.env }) {
  return new Promise((resolve, reject) => {
    if (!cli) { reject(new Error("OpenCode CLI not found: set becti.tiers.<tier>.lm.cli")); return; }
    prepareHome(home);
    const work = fs.mkdtempSync(path.join(os.tmpdir(), "wa-nero-oc-work-"));
    const done = () => { try { fs.rmSync(work, { recursive: true, force: true }); } catch (_) {} };
    const args = [...cliArgs, "run", "--standalone", "-m", `opencode/${model}`, "--format", "json", prompt];
    const child = spawn(cli, args, { cwd: work, env: privateEnv(home, env), windowsHide: true, stdio: ["ignore", "pipe", "pipe"] });
    let out = "", err = "", outBytes = 0, settled = false;
    const finish = (fn, value) => { if (settled) return; settled = true; clearTimeout(timer); done(); fn(value); };
    const timer = setTimeout(() => { killTree(child); finish(reject, new Error(`OpenCode ${model} timed out after ${Math.round(timeoutMs / 1000)} s`)); }, timeoutMs);
    child.stdout.on("data", d => {
      if (settled) return;
      outBytes += d.length;
      if (outBytes > MAX_OUTPUT_BYTES) { killTree(child); finish(reject, new Error(`OpenCode ${model} output exceeded 4 MiB`)); return; }
      out += d;
    });
    child.stderr.on("data", d => { if (!settled) err = (err + d).slice(-8192); });
    child.on("error", error => finish(reject, error));
    // `exit` can arrive before the stdout/stderr pipes finish draining. Wait
    // for `close` so the last JSON text event is included before parsing.
    child.on("close", code => {
      let text = "", failure = "";
      for (const line of out.split(/\r?\n/)) {
        if (!line.trim()) continue;
        let event;
        try { event = JSON.parse(line); } catch (_) { continue; }
        if (event.type === "text" && event.part && typeof event.part.text === "string") text += event.part.text;
        else if (event.type === "error") failure = (event.error && (event.error.message || event.error.type)) || "provider error";
      }
      if (text.trim()) finish(resolve, text);
      else finish(reject, new Error(`OpenCode ${model}: ${failure || err.slice(0, 200).trim() || `no answer (exit ${code})`}`));
    });
  });
}

module.exports = { findOpencodeCli, prepareHome, privateEnv, flattenMessages, runOpencode, SCHEMA_HINT, PRIVATE_CONFIG, defaultHome };
