#!/usr/bin/env node
/**
 * pi-antigravity-gateway — OpenAI-compatible gateway for Google Antigravity
 * (Cloud Code Assist), rewritten as a standalone server for PIKAMC hosting.
 *
 * Based on Rahularya01/pi-antigravity wire protocol:
 *   - OAuth2 PKCE login + refresh (client id/secret, scopes, redirect)
 *   - project discovery via /v1internal:loadCodeAssist
 *   - streaming chat via /v1internal:streamGenerateContent?alt=sse
 * Exposes /v1/models, /v1/chat/completions, /health and an admin dashboard.
 * Zero runtime dependencies except Node built-ins (Node >=22).
 */
import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { URL } from "node:url";

const ROOT = process.env.GATEWAY_HOME || "/home/container/antigravity-data";
const DATA = path.join(ROOT, "data");
const ACCOUNTS_FILE = path.join(DATA, "accounts.json");
const CONFIG_FILE = path.join(DATA, "config.json");
const PASS_FILE = path.join(DATA, "admin_pass.txt");
const AUDIT_FILE = path.join(DATA, "audit.jsonl");

const PORT = Number(process.env.GATEWAY_PORT || process.env.PORT || 18989);
const HOST = process.env.GATEWAY_HOST || "127.0.0.1";
const PUBLIC_ORIGIN = process.env.GATEWAY_PUBLIC_ORIGIN || `http://${HOST}:${PORT}`;
const API_KEY = (process.env.GATEWAY_API_KEY || "").trim();
const NO_AUTH = process.env.GATEWAY_NO_AUTH === "1";
const LISTEN_PORT = Number(process.env.SERVER_PORT || PORT);

const ENDPOINTS = ["https://daily-cloudcode-pa.googleapis.com", "https://cloudcode-pa.googleapis.com"];
const CLIENT_ID = process.env.ANTIGRAVITY_CLIENT_ID ||
  Buffer.from("MTA3MTAwNjA2MDU5MS10bWhzc2luMmgyMWxjcmUyMzV2dG9sb2poNGc0MDNlc5hcHBzLmdvb2dsZXVzZXJjb250ZW50LmNvbQ==", "base64").toString();
const CLIENT_SECRET = process.env.ANTIGRAVITY_CLIENT_SECRET ||
  Buffer.from("R09DU1BYLUs1OEZXUjQ4NkxkTEoxbUxCOHNYQzR6NnFEQWY=", "base64").toString();
const REDIRECT_URI = "http://localhost:51121/oauth-callback";
const AUTH_URL = "https://accounts.google.com/o/oauth2/v2/auth";
const TOKEN_URL = "https://oauth2.googleapis.com/token";
const SCOPES = [
  "https://www.googleapis.com/auth/aicode",
  "https://www.googleapis.com/auth/cloud-platform",
  "https://www.googleapis.com/auth/userinfo.email",
  "https://www.googleapis.com/auth/userinfo.profile",
  "https://www.googleapis.com/auth/cclog",
  "https://www.googleapis.com/auth/experimentsandconfigs",
];
const UA = "antigravity/cli/1.5.5 (aidev_client; os_type=linux; arch=amd64; cl=982146307; auth_method=consumer)";

const MODELS = [
  { id: "gemini-3.8-flash", name: "Gemini 3.8 Flash", ctx: 1048576, routing: { off: "gemini-3.8-flash-low", low: "gemini-3.8-flash-low", medium: "gemini-3.8-flash-medium", high: "gemini-3.8-flash-high" } },
  { id: "gemini-3.7-flash", name: "Gemini 3.7 Flash", ctx: 1048576, routing: { off: "gemini-3.7-flash-low", low: "gemini-3.7-flash-low", medium: "gemini-3.7-flash-medium", high: "gemini-3.7-flash-high" } },
  { id: "gemini-3.6-flash", name: "Gemini 3.6 Flash", ctx: 1048576, routing: { off: "gemini-3.6-flash-low", low: "gemini-3.6-flash-low", medium: "gemini-3.6-flash-medium", high: "gemini-3.6-flash-high" } },
  { id: "gemini-3.5-flash", name: "Gemini 3.5 Flash", ctx: 1048576, routing: { off: "gemini-3.5-flash-extra-low", low: "gemini-3.5-flash-extra-low", medium: "gemini-3.5-flash-low", high: "gemini-3-flash-agent" } },
  { id: "gemini-3.1-pro", name: "Gemini 3.1 Pro", ctx: 1048576, routing: { off: "gemini-3.1-pro-low", low: "gemini-3.1-pro-low", medium: "gemini-3.1-pro-low", high: "gemini-pro-agent" } },
  { id: "claude-opus-4-6", name: "Claude Opus 4.6", ctx: 250000, routing: { off: "claude-opus-4-6-thinking", low: "claude-opus-4-6-thinking", medium: "claude-opus-4-6-thinking", high: "claude-opus-4-6-thinking" } },
  { id: "claude-sonnet-4-6", name: "Claude Sonnet 4.6", ctx: 200000, routing: { off: "claude-sonnet-4-6", low: "claude-sonnet-4-6", medium: "claude-sonnet-4-6", high: "claude-sonnet-4-6" } },
  { id: "gpt-oss-120b", name: "GPT-OSS 120B", ctx: 131072, routing: { off: "gpt-oss-120b-medium", low: "gpt-oss-120b-medium", medium: "gpt-oss-120b-medium", high: "gpt-oss-120b-medium" } },
];

fs.mkdirSync(DATA, { recursive: true, mode: 0o700 });
fs.chmodSync(DATA, 0o700);

function readJson(file, fallback) {
  try { return JSON.parse(fs.readFileSync(file, "utf8")); } catch { return fallback; }
}
function writeJson(file, value) {
  const tmp = `${file}.${process.pid}.tmp`;
  fs.writeFileSync(tmp, JSON.stringify(value, null, 2) + "\n", { encoding: "utf8", mode: 0o600 });
  fs.renameSync(tmp, file);
  fs.chmodSync(file, 0o600);
}
function audit(event, detail = {}) {
  try {
    fs.appendFileSync(AUDIT_FILE, JSON.stringify({ at: Date.now(), event, ...detail }) + "\n", { mode: 0o600 });
  } catch {}
}
function hashPassword(pw, salt = crypto.randomBytes(16).toString("base64")) {
  const hash = crypto.pbkdf2Sync(pw, salt, 200000, 32, "sha256").toString("base64");
  return `pbkdf2_sha256$200000$${salt}$${hash}`;
}
function verifyPassword(pw, stored) {
  try {
    const [, rounds, salt, hash] = String(stored).split("$");
    const calc = crypto.pbkdf2Sync(pw, salt, Number(rounds), 32, "sha256").toString("base64");
    return crypto.timingSafeEqual(Buffer.from(calc), Buffer.from(hash));
  } catch { return false; }
}

function password() {
  if (fs.existsSync(PASS_FILE)) return fs.readFileSync(PASS_FILE, "utf8").trim();
  const pw = process.env.GATEWAY_ADMIN_PASSWORD || crypto.randomBytes(18).toString("base64url");
  fs.writeFileSync(PASS_FILE, pw + "\n", { mode: 0o600 });
  console.log("[auth] admin password generated at", PASS_FILE);
  return pw;
}
const ADMIN_PASSWORD = password();

function config() {
  let c = readJson(CONFIG_FILE, null);
  if (!c) {
    c = { admin_hash: hashPassword(ADMIN_PASSWORD), accounts: {}, active: null, created: Date.now() };
    writeJson(CONFIG_FILE, c);
  }
  if (!c.admin_hash && ADMIN_PASSWORD) { c.admin_hash = hashPassword(ADMIN_PASSWORD); writeJson(CONFIG_FILE, c); }
  return c;
}
function saveConfig(c) { writeJson(CONFIG_FILE, c); }
function accounts() { return config().accounts || {}; }
function activeAccount() {
  const c = config();
  const key = c.active;
  return key && c.accounts?.[key] ? c.accounts[key] : (Object.values(c.accounts || {})[0] || null);
}

function stableProjectId(seed) {
  const bytes = crypto.createHash("sha1").update(`antigravity:${seed}`).digest().subarray(0, 16);
  bytes[6] = (bytes[6] & 0x0f) | 0x50;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  const hex = [...bytes].map((b) => b.toString(16).padStart(2, "0")).join("");
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
}
function headers(token) {
  return { Authorization: `Bearer ${token}`, "Content-Type": "application/json", "User-Agent": UA };
}
async function discoverProject(token) {
  for (const ep of ENDPOINTS) {
    try {
      const res = await fetch(`${ep}/v1internal:loadCodeAssist`, {
        method: "POST", headers: headers(token),
        body: JSON.stringify({ metadata: { ideType: "ANTIGRAVITY" } }),
        signal: AbortSignal.timeout(8000),
      });
      if (!res.ok) continue;
      const j = await res.json();
      const pid = j?.cloudaicompanionProject?.id || j?.projectId || j?.project?.id ||
        j?.currentTier?.cloudaicompanionProject?.id;
      if (pid) return pid;
    } catch {}
  }
  return undefined;
}
async function refreshIfNeeded(acc) {
  if (acc.expires && Date.now() < acc.expires - 5 * 60 * 1000 && acc.access) return acc;
  if (!acc.refresh) throw new Error("account has no refresh token");
  const res = await fetch(TOKEN_URL, {
    method: "POST", headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ client_id: CLIENT_ID, client_secret: CLIENT_SECRET, refresh_token: acc.refresh, grant_type: "refresh_token" }).toString(),
    signal: AbortSignal.timeout(20000),
  });
  if (!res.ok) throw new Error(`token refresh failed: HTTP ${res.status} ${(await res.text()).slice(0, 200)}`);
  const d = await res.json();
  const c = config();
  const key = Object.keys(c.accounts || {}).find((k) => c.accounts[k].refresh === acc.refresh) || c.active;
  const updated = {
    ...acc,
    access: d.access_token,
    refresh: d.refresh_token || acc.refresh,
    expires: Date.now() + (d.expires_in || 3600) * 1000 - 5 * 60 * 1000,
  };
  if (key && c.accounts?.[key]) { c.accounts[key].access = updated.access; c.accounts[key].refresh = updated.refresh; c.accounts[key].expires = updated.expires; saveConfig(c); }
  audit("token_refresh", { account: acc.email || key || "unknown" });
  return updated;
}
function accountId(creds) {
  return (creds.email || "").trim().toLowerCase() ||
    `acct-${crypto.createHash("sha256").update(creds.refresh || "").digest("hex").slice(0, 16)}`;
}
function saveAccount(creds) {
  const c = config();
  c.accounts = c.accounts || {};
  const id = accountId(creds);
  c.accounts[id] = { ...creds, accountId: id, addedAt: c.accounts[id]?.addedAt || Date.now(), lastUsedAt: Date.now() };
  c.active = c.active || id;
  saveConfig(c);
  audit("account_saved", { account: id });
  return id;
}

// ---------- OAuth (PKCE) headless login ----------
const logins = new Map(); // id -> { state, verifier, url, status, addedAt }
function b64url(buf) { return Buffer.from(buf).toString("base64url"); }
function startLogin() {
  const verifier = b64url(crypto.randomBytes(32));
  const challenge = crypto.createHash("sha256").update(verifier).digest("base64url");
  const state = b64url(crypto.randomBytes(32));
  const id = crypto.randomBytes(8).toString("hex");
  const params = new URLSearchParams({
    client_id: CLIENT_ID, response_type: "code", redirect_uri: REDIRECT_URI,
    scope: SCOPES.join(" "), code_challenge: challenge, code_challenge_method: "S256",
    state, access_type: "offline", prompt: "consent",
  });
  logins.set(id, { id, state, verifier, url: `${AUTH_URL}?${params.toString()}`, status: "pending", addedAt: Date.now() });
  setTimeout(() => { if (logins.get(id)?.status === "pending") logins.get(id).status = "expired"; }, 10 * 60 * 1000).unref();
  return logins.get(id);
}
async function completeLogin(id, callbackUrl) {
  const login = logins.get(id);
  if (!login || login.status !== "pending") throw new Error("login not found or expired");
  const u = new URL(callbackUrl);
  const code = u.searchParams.get("code");
  const state = u.searchParams.get("state");
  if (!code) throw new Error("no code in callback URL");
  if (state !== login.state) throw new Error("state mismatch");
  const res = await fetch(TOKEN_URL, {
    method: "POST", headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ client_id: CLIENT_ID, client_secret: CLIENT_SECRET, code, grant_type: "authorization_code", redirect_uri: REDIRECT_URI, code_verifier: login.verifier }).toString(),
    signal: AbortSignal.timeout(20000),
  });
  if (!res.ok) throw new Error(`token exchange failed: HTTP ${res.status} ${(await res.text()).slice(0, 200)}`);
  const d = await res.json();
  if (!d.refresh_token) throw new Error("no refresh token (allow offline access)");
  let email = "";
  try {
    const me = await fetch("https://www.googleapis.com/oauth2/v1/userinfo?alt=json", { headers: { Authorization: `Bearer ${d.access_token}` }, signal: AbortSignal.timeout(8000) });
    if (me.ok) email = (await me.json()).email || "";
  } catch {}
  const projectId = await discoverProject(d.access_token) || stableProjectId(email || "antigravity-default");
  const creds = { email, refresh: d.refresh_token, access: d.access_token, expires: Date.now() + (d.expires_in || 3600) * 1000 - 5 * 60 * 1000, projectId };
  const key = saveAccount(creds);
  login.status = "done";
  audit("login_success", { account: key });
  return key;
}

// ---------- OpenAI <-> Antigravity translation ----------
function runtimeModel(modelId, reasoning) {
  const m = MODELS.find((x) => x.id === modelId) || MODELS[0];
  const effort = (!reasoning || reasoning === "off") ? "off" : reasoning;
  return m.routing[effort] || m.routing.low || m.routing.off || m.id;
}
function toContents(messages) {
  const contents = [];
  let systemParts = [];
  for (const m of messages || []) {
    const role = m.role;
    if (role === "system" || role === "developer") {
      const text = typeof m.content === "string" ? m.content : Array.isArray(m.content) ? m.content.map((x) => x?.text || "").join("\n") : "";
      if (text.trim()) systemParts.push({ text: text.trim() });
      continue;
    }
    let parts = [];
    const c = m.content;
    if (typeof c === "string") {
      if (c.trim()) parts.push({ text: c });
    } else if (Array.isArray(c)) {
      for (const item of c) {
        if (!item || typeof item !== "object") continue;
        if (item.type === "text" && item.text) parts.push({ text: item.text });
        else if (item.type === "image_url") {
          const url = item.image_url?.url || "";
          const match = url.match(/^data:([^;]+);base64,(.+)$/s);
          if (match) parts.push({ inlineData: { mimeType: match[1], data: match[2] } });
        }
      }
    }
    if (role === "assistant" && Array.isArray(m.tool_calls)) {
      for (const tc of m.tool_calls) {
        parts.push({ functionCall: { name: tc.function?.name || tc.name || "tool", args: (() => { try { return typeof tc.function?.arguments === "string" ? JSON.parse(tc.function.arguments) : (tc.function?.arguments || {}); } catch { return {}; } })() } });
      }
    }
    if (role === "tool") {
      parts = [{ functionResponse: { name: m.name || "tool", response: { output: typeof c === "string" ? c : JSON.stringify(c) } } }];
    }
    if (!parts.length) continue;
    const geminiRole = (role === "assistant" || role === "tool") ? "model" : "user";
    const last = contents[contents.length - 1];
    if (last && last.role === geminiRole) last.parts.push(...parts);
    else contents.push({ role: geminiRole, parts });
  }
  return { contents, systemParts };
}
function convertTools(tools) {
  if (!Array.isArray(tools) || !tools.length) return undefined;
  const declarations = tools.map((t) => ({
    name: t.function?.name || t.name,
    description: t.function?.description || t.description || "",
    parameters: t.function?.parameters || t.parameters || { type: "OBJECT", properties: {} },
  })).filter((d) => d.name);
  return declarations.length ? { functionDeclarations: declarations } : undefined;
}
function buildBody(payload, runtime) {
  const { contents, systemParts } = toContents(payload.messages);
  const modelId = String(payload.model || "").replace(/^antigravity\//, "");
  const model = MODELS.find((x) => x.id === modelId) || MODELS[0];
  const reasoning = payload.reasoning?.effort || payload.reasoning || (modelId.includes("flash") ? "medium" : "low");
  const rt = runtimeModel(model.id, reasoning);
  const body = { contents };
  if (systemParts.length) body.systemInstruction = { role: "user", parts: systemParts };
  const gc = {};
  if (payload.temperature !== undefined) gc.temperature = payload.temperature;
  if (payload.max_tokens !== undefined) gc.maxOutputTokens = Math.min(payload.max_tokens, 65536);
  else gc.maxOutputTokens = Math.min(model.ctx > 200000 ? 65536 : 32768, 65536);
  if (reasoning && reasoning !== "off") gc.thinkingConfig = { thinkingBudget: reasoning === "high" ? 8192 : reasoning === "medium" ? 4096 : 1024, includeThoughts: true };
  body.generationConfig = gc;
  const tools = convertTools(payload.tools);
  if (tools) body.tools = tools;
  if (payload.tool_choice?.type === "function") body.toolConfig = { functionCallingConfig: { mode: "ANY", allowedFunctionNames: [payload.tool_choice.function?.name] } };
  return { body, runtime: rt, model };
}

async function* streamChat(payload, acc) {
  const { body, runtime, model } = buildBody(payload, null);
  const url = `${ENDPOINTS[0]}/v1internal:streamGenerateContent?alt=sse`;
  const res = await fetch(url, { method: "POST", headers: headers(acc.access), body: JSON.stringify(body), signal: AbortSignal.timeout(Number(process.env.GATEWAY_TIMEOUT_MS || 300000)) });
  if (!res.ok) throw new Error(`Antigravity HTTP ${res.status}: ${(await res.text()).slice(0, 400)}`);
  if (!res.body) throw new Error("no response body");
  const reader = res.body.getReader();
  const decoder = new TextDecoder();
  let buffer = "";
  let finishReason = null;
  while (true) {
    const { done, value } = await reader.read();
    if (done) break;
    buffer += decoder.decode(value, { stream: true });
    let idx;
    while ((idx = buffer.indexOf("\n")) !== -1) {
      const line = buffer.slice(0, idx).replace(/\r$/, "");
      buffer = buffer.slice(idx + 1);
      if (!line.startsWith("data:")) continue;
      const json = line.slice(5).trim();
      if (!json || json === "[DONE]") continue;
      let chunk;
      try { chunk = JSON.parse(json); } catch { continue; }
      if (chunk.error) throw new Error(chunk.error.message || JSON.stringify(chunk.error).slice(0, 300));
      const data = chunk.response || chunk;
      const cand = data.candidates?.[0];
      if (cand?.finishReason) finishReason = cand.finishReason;
      for (const part of cand?.content?.parts || []) {
        if (part.text !== undefined) {
          yield { part, thinking: part.thought === true, runtime, model };
        }
        if (part.functionCall) yield { part, functionCall: true, runtime, model };
      }
    }
  }
  if (!finishReason) audit("stream_no_finish", { model: model.id });
}

// ---------- HTTP helpers ----------
function json(res, status, obj) {
  const body = JSON.stringify(obj);
  res.writeHead(status, { "Content-Type": "application/json", "Content-Length": Buffer.byteLength(body), "Access-Control-Allow-Origin": "*" });
  res.end(body);
}
function readBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    req.on("data", (c) => { chunks.push(c); if (Buffer.concat(chunks).length > 32 * 1024 * 1024) { reject(new Error("body too large")); req.destroy(); } });
    req.on("end", () => resolve(Buffer.concat(chunks).toString("utf8")));
    req.on("error", reject);
  });
}
function authorized(req, url) {
  if (NO_AUTH) return true;
  if (url.pathname.startsWith("/admin") || url.pathname === "/login") return true; // dashboard handles its own session
  const auth = req.headers.authorization || "";
  const key = auth.replace(/^Bearer\s+/i, "").trim();
  if (API_KEY && key === API_KEY) return true;
  // keys created from the dashboard are persisted in config and work without env
  if (key && config().keys?.[key]) return true;
  // allow dashboard-issued session token for API calls from the same browser
  const session = req.headers["x-gateway-session"] || "";
  if (session && validSession(session)) return true;
  return false;
}
const sessions = new Map();
function issueSession() {
  const token = b64url(crypto.randomBytes(32));
  sessions.set(token, Date.now() + 12 * 3600 * 1000);
  return token;
}
function validSession(t) {
  const exp = sessions.get(t);
  if (!exp) return false;
  if (exp < Date.now()) { sessions.delete(t); return false; }
  return true;
}

// ---------- Dashboard ----------
function dashboardHtml() {
  return `<!doctype html><html lang="vi"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Antigravity Gateway</title><style>
:root{color-scheme:dark;--bg:#0b0c0f;--card:#15171d;--line:#262a35;--accent:#e50914;--txt:#e8e8ea;--mut:#9297a3}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--txt);font:14px system-ui,Segoe UI,Roboto,sans-serif}
header{display:flex;align-items:center;gap:12px;padding:16px 22px;border-bottom:1px solid var(--line);background:var(--card)}
.logo{width:10px;height:10px;border-radius:50%;background:var(--accent);box-shadow:0 0 12px var(--accent)}
h1{font-size:16px;margin:0;font-weight:650}.sub{color:var(--mut);font-size:12px;margin-left:auto}
main{max-width:1080px;margin:26px auto;padding:0 18px;display:grid;gap:18px}
.card{background:var(--card);border:1px solid var(--line);border-radius:12px;padding:18px}
.card h2{font-size:14px;margin:0 0 14px;color:var(--mut);text-transform:uppercase;letter-spacing:.06em}
.row{display:flex;gap:10px;align-items:center;flex-wrap:wrap}
button,input{font:inherit;color:var(--txt);background:#1d2028;border:1px solid var(--line);border-radius:8px;padding:9px 12px}
button{cursor:pointer;background:var(--accent);border-color:var(--accent);font-weight:600}
button.ghost{background:transparent;border-color:var(--line);color:var(--mut)}
table{width:100%;border-collapse:collapse}td,th{text-align:left;padding:9px 8px;border-bottom:1px solid var(--line);font-size:13px}
th{color:var(--mut);font-weight:500}.ok{color:#4ade80}.bad{color:#fb7185}.mono{font-family:ui-monospace,monospace;font-size:12px;word-break:break-all}
code{background:#0f1115;border:1px solid var(--line);padding:2px 6px;border-radius:5px}
#msg{color:#fbbf24;min-height:18px}.pill{padding:3px 9px;border-radius:99px;background:#1d2028;border:1px solid var(--line);font-size:11px}
</style></head><body>
<header><span class="logo"></span><h1>Antigravity Gateway</h1><span class="sub">pi-antigravity · PIKAMC</span></header>
<main>
<section class="card" id="loginCard"><h2>1 · Đăng nhập Google (headless)</h2>
<div class="row"><button onclick="startLogin()">Tạo liên kết đăng nhập</button><span id="msg"></span></div>
<div id="loginBox" style="display:none;margin-top:14px">
<p style="color:var(--mut)">Mở link này, đăng nhập Google, copy URL redirect (dù báo lỗi trang) rồi dán vào ô bên dưới:</p>
<a id="authLink" target="_blank" class="mono" style="color:#7dd3fc"></a>
<div class="row" style="margin-top:10px"><input id="cbUrl" placeholder="http://localhost:51121/oauth-callback?code=...&state=..." style="flex:1;min-width:280px"><button onclick="finishLogin()">Xác nhận</button></div>
</div></section>
<section class="card"><h2>2 · Tài khoản</h2><div id="accounts">Đang tải…</div>
<div class="row" style="margin-top:12px"><input id="newKey" placeholder="Tên API key (tùy chọn)" style="flex:1"><button onclick="createKey()">Tạo API key</button></div>
<div id="keys" style="margin-top:12px"></div></section>
<section class="card"><h2>3 · Models</h2><div id="models">Đang tải…</div></section>
<section class="card"><h2>4 · Health</h2><div id="health">Đang tải…</div></section>
<section class="card"><h2>5 · Endpoint mẫu</h2>
<div class="mono">GET <code>${PUBLIC_ORIGIN}/v1/models</code><br>POST <code>${PUBLIC_ORIGIN}/v1/chat/completions</code><br>Authorization: <code>Bearer &lt;API_KEY&gt;</code></div></section>
</main>
<script>
const S=sessionStorage.getItem('ag_session')||'';
async function api(p,o={}){o.headers=Object.assign({},o.headers||{},S?{'x-gateway-session':S}:{});const r=await fetch(p,o);const t=await r.text();let j;try{j=JSON.parse(t)}catch{j={error:t}}if(!r.ok)throw new Error(j.error||('HTTP '+r.status));return j}
function login(){const p=prompt('Admin password:');if(!p)return;fetch('/admin/api/login',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({password:p})}).then(r=>r.json()).then(j=>{if(j.token){sessionStorage.setItem('ag_session',j.token);location.reload()}else alert(j.error||'Sai mật khẩu')})}
if(!S)login();
async function startLogin(){try{const j=await api('/admin/api/oauth/start',{method:'POST'});document.getElementById('authLink').href=j.url;document.getElementById('authLink').textContent=j.url;document.getElementById('loginBox').style.display='block';document.getElementById('msg').textContent='Đã tạo. Mở link và dán callback.';window.__loginId=j.id}catch(e){document.getElementById('msg').textContent=e.message}}
async function finishLogin(){try{const j=await api('/admin/api/oauth/complete',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({id:window.__loginId,url:document.getElementById('cbUrl').value})});document.getElementById('msg').textContent='Đã thêm tài khoản: '+j.account;loadAccounts()}catch(e){document.getElementById('msg').textContent=e.message}}
async function loadAccounts(){try{const j=await api('/admin/api/accounts');document.getElementById('accounts').innerHTML=j.accounts.length?('<table><tr><th>Email / ID</th><th>Active</th><th>Project</th><th></th></tr>'+j.accounts.map(a=>'<tr><td class="mono">'+esc(a.id)+'</td><td>'+(a.active?'<span class="ok">yes</span>':'no')+'</td><td class="mono">'+esc(a.projectId||'')+'</td><td><button class="ghost" onclick="setActive(\\''+esc(a.id)+'\\')">Dùng</button> <button class="ghost" onclick="delAccount(\\''+esc(a.id)+'\\')">Xóa</button></td></tr>').join('')+'</table>'):'<span class="bad">Chưa có tài khoản — đăng nhập ở bước 1.</span>'}catch(e){document.getElementById('accounts').textContent=e.message}}
async function setActive(id){await api('/admin/api/accounts/active',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({id})});loadAccounts()}
async function delAccount(id){if(!confirm('Xóa tài khoản '+id+'?'))return;await api('/admin/api/accounts/'+encodeURIComponent(id),{method:'DELETE'});loadAccounts()}
async function createKey(){const label=document.getElementById('newKey').value||'key-'+Date.now();const j=await api('/admin/api/keys',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({label})});document.getElementById('keys').innerHTML='<span class="bad">Copy ngay: </span><code>'+esc(j.key)+'</code>';loadKeys()}
async function loadKeys(){try{const j=await api('/admin/api/keys');document.getElementById('keys').insertAdjacentHTML('beforeend','<div style="margin-top:8px;color:var(--mut)">Keys: '+j.keys.map(k=>esc(k.label)).join(', ')+'</div>')}catch{}}
async function loadModels(){try{const j=await api('/v1/models',{headers:{'Authorization':'Bearer '+(window.__apiKey||'')}});document.getElementById('models').innerHTML=j.data.map(m=>'<span class="pill" style="margin:3px">'+esc(m.id)+'</span>').join('')}catch(e){document.getElementById('models').textContent=e.message}}
async function loadHealth(){try{const j=await api('/health');document.getElementById('health').innerHTML='<span class="'+(j.ok?'ok':'bad')+'">'+esc(j.status)+'</span> · accounts: '+j.accounts+' · uptime: '+j.uptime_sec+'s'}catch(e){document.getElementById('health').textContent=e.message}}
function esc(s){return String(s).replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]))}
loadAccounts();loadModels();loadHealth();
</script></body></html>`;
}

// ---------- Router ----------
const startedAt = Date.now();
const server = http.createServer(async (req, res) => {
  try {
    const url = new URL(req.url || "/", PUBLIC_ORIGIN);
    const p = url.pathname;

    if (p === "/" || p === "/admin") {
      res.writeHead(200, { "Content-Type": "text/html; charset=utf-8" });
      return res.end(dashboardHtml());
    }
    if (p === "/health") {
      const c = config();
      return json(res, 200, { ok: true, status: "healthy", service: "pi-antigravity-gateway", accounts: Object.keys(c.accounts || {}).length, models: MODELS.length, uptime_sec: Math.floor((Date.now() - startedAt) / 1000) });
    }
    if (p === "/login") {
      if (req.method !== "POST") return json(res, 405, { error: "POST required" });
      const body = JSON.parse(await readBody(req) || "{}");
      if (!verifyPassword(String(body.password || ""), config().admin_hash)) { audit("login_fail"); return json(res, 401, { error: "invalid password" }); }
      const token = issueSession();
      audit("login_ok");
      return json(res, 200, { token });
    }
    if (p === "/admin/api/login") {
      if (req.method !== "POST") return json(res, 405, { error: "POST required" });
      const body = JSON.parse(await readBody(req) || "{}");
      if (!verifyPassword(String(body.password || ""), config().admin_hash)) { audit("login_fail"); return json(res, 401, { error: "invalid password" }); }
      return json(res, 200, { token: issueSession() });
    }

    // Everything below /admin/api requires session
    if (p.startsWith("/admin/api/")) {
      const session = req.headers["x-gateway-session"] || (req.headers.cookie || "").match(/ag_session=([^;]+)/)?.[1] || "";
      if (!validSession(session)) return json(res, 401, { error: "unauthorized" });

      if (p === "/admin/api/oauth/start" && req.method === "POST") {
        const login = startLogin();
        return json(res, 200, { id: login.id, url: login.url });
      }
      if (p === "/admin/api/oauth/complete" && req.method === "POST") {
        const body = JSON.parse(await readBody(req) || "{}");
        try { return json(res, 200, { account: await completeLogin(String(body.id || ""), String(body.url || "")) }); }
        catch (e) { return json(res, 400, { error: e.message }); }
      }
      if (p === "/admin/api/accounts" && req.method === "GET") {
        const c = config();
        const list = Object.values(c.accounts || {}).map((a) => ({ id: a.accountId || a.email || "", email: a.email || "", active: c.active === (a.accountId || a.email), projectId: a.projectId || "", expires: a.expires || 0 }));
        return json(res, 200, { accounts: list });
      }
      if (p === "/admin/api/accounts/active" && req.method === "POST") {
        const body = JSON.parse(await readBody(req) || "{}");
        const c = config();
        if (!c.accounts?.[body.id]) return json(res, 404, { error: "account not found" });
        c.active = body.id; saveConfig(c);
        return json(res, 200, { ok: true });
      }
      if (p.startsWith("/admin/api/accounts/") && req.method === "DELETE") {
        const id = decodeURIComponent(p.slice("/admin/api/accounts/".length));
        const c = config(); delete c.accounts?.[id];
        if (c.active === id) c.active = Object.keys(c.accounts || {})[0] || null;
        saveConfig(c); audit("account_removed", { account: id });
        return json(res, 200, { ok: true });
      }
      if (p === "/admin/api/keys" && req.method === "GET") {
        const c = config();
        return json(res, 200, { keys: Object.values(c.keys || {}).map((k) => ({ label: k.label, created: k.created })) });
      }
      if (p === "/admin/api/keys" && req.method === "POST") {
        const body = JSON.parse(await readBody(req) || "{}");
        const key = "agw_" + b64url(crypto.randomBytes(24));
        const c = config(); c.keys = c.keys || {};
        c.keys[key] = { label: body.label || "key", created: Date.now() };
        saveConfig(c); audit("key_created", { label: body.label });
        return json(res, 200, { key });
      }
      if (p.startsWith("/admin/api/keys/") && req.method === "DELETE") {
        const key = decodeURIComponent(p.slice("/admin/api/keys/".length));
        const c = config(); delete c.keys?.[key]; saveConfig(c);
        return json(res, 200, { ok: true });
      }
      return json(res, 404, { error: "not found" });
    }

    if (p === "/v1/models") {
      if (!authorized(req, url)) return json(res, 401, { error: "invalid api key" });
      return json(res, 200, { object: "list", data: MODELS.map((m) => ({ id: m.id, object: "model", created: 0, owned_by: "antigravity", context_window: m.ctx })) });
    }
    if (p === "/v1/chat/completions") {
      if (req.method !== "POST") return json(res, 405, { error: "POST required" });
      if (!authorized(req, url)) return json(res, 401, { error: "invalid api key" });
      const payload = JSON.parse(await readBody(req));
      let acc = activeAccount();
      if (!acc) return json(res, 503, { error: "no account configured — open dashboard and login" });
      try { acc = await refreshIfNeeded(acc); }
      catch (e) { return json(res, 502, { error: e.message }); }
      const requestedModel = String(payload.model || "").replace(/^antigravity\//, "");
      const modelInfo = MODELS.find((m) => m.id === requestedModel) || MODELS[0];
      if (payload.stream) {
        res.writeHead(200, { "Content-Type": "text/event-stream; charset=utf-8", "Cache-Control": "no-cache", Connection: "keep-alive", "X-Accel-Buffering": "no" });
        const id = "chatcmpl-" + crypto.randomBytes(8).toString("hex");
        const created = Math.floor(Date.now() / 1000);
        const send = (obj) => res.write(`data: ${JSON.stringify(obj)}\n\n`);
        try {
          for await (const ev of streamChat({ ...payload, model: modelInfo.id }, acc)) {
            let delta = {};
            if (ev.functionCall) {
              delta.tool_calls = [{ index: 0, id: "call_" + crypto.randomBytes(4).toString("hex"), type: "function", function: { name: ev.part.functionCall.name, arguments: JSON.stringify(ev.part.functionCall.args || {}) } }];
            } else {
              delta.content = ev.part.text || "";
              if (ev.thinking) delta.reasoning_content = ev.part.text || "";
            }
            send({ id, object: "chat.completion.chunk", created, model: requestedModel, choices: [{ index: 0, delta, finish_reason: null }] });
          }
          send({ id, object: "chat.completion.chunk", created, model: requestedModel, choices: [{ index: 0, delta: {}, finish_reason: "stop" }] });
          res.write("data: [DONE]\n\n");
        } catch (e) {
          send({ error: { message: e.message, type: "gateway_error" } });
          res.write("data: [DONE]\n\n");
        }
        return res.end();
      }
      try {
        let content = "";
        let reasoning = "";
        const toolCalls = [];
        for await (const ev of streamChat({ ...payload, model: modelInfo.id }, acc)) {
          if (ev.functionCall) toolCalls.push({ id: "call_" + crypto.randomBytes(4).toString("hex"), type: "function", function: { name: ev.part.functionCall.name, arguments: JSON.stringify(ev.part.functionCall.args || {}) } });
          else if (ev.thinking) reasoning += ev.part.text || "";
          else content += ev.part.text || "";
        }
        const message = { role: "assistant", content };
        if (reasoning) message.reasoning_content = reasoning;
        if (toolCalls.length) message.tool_calls = toolCalls;
        return json(res, 200, {
          id: "chatcmpl-" + crypto.randomBytes(8).toString("hex"), object: "chat.completion",
          created: Math.floor(Date.now() / 1000), model: requestedModel,
          choices: [{ index: 0, message, finish_reason: toolCalls.length ? "tool_calls" : "stop" }],
          usage: { prompt_tokens: 0, completion_tokens: 0, total_tokens: 0 },
        });
      } catch (e) { return json(res, 502, { error: e.message }); }
    }

    if (p === "/admin/api/oauth/pending") return json(res, 200, { pending: [...logins.values()].filter((l) => l.status === "pending").length });
    return json(res, 404, { error: "not found" });
  } catch (e) {
    console.error("[error]", e);
    try { return json(res, 500, { error: e.message }); } catch {}
  }
});

server.listen(PORT, HOST, () => {
  console.log(`[gateway] antigravity OpenAI-compatible API on http://${HOST}:${PORT}/v1`);
  console.log(`[gateway] dashboard on http://${HOST}:${PORT}/`);
  console.log(`[gateway] public origin ${PUBLIC_ORIGIN} | auth ${NO_AUTH ? "DISABLED" : "enabled"}`);
  if (!NO_AUTH && !process.env.GATEWAY_ADMIN_PASSWORD) console.log(`[gateway] admin password file: ${PASS_FILE}`);
});
