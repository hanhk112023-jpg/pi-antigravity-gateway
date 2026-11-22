#!/usr/bin/env node
/**
 * PIKAMC launcher for pi-antigravity-gateway.
 * - clones/updates this repo into /home/container/gateway-app
 * - keeps credentials OUTSIDE repo at /home/container/antigravity-data
 * - runs the OpenAI-compatible gateway on loopback and forwards raw TCP/HTTP
 *   allocation (SERVER_PORT) to it, rewriting Host/Origin to loopback.
 * - checks GitHub every 5 minutes and hard-resets + restarts on change.
 */
import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import { spawn, spawnSync } from "node:child_process";

const ROOT = "/home/container";
const REPO = path.join(ROOT, "gateway-app");
const DATA = path.join(ROOT, "antigravity-data");
const REPO_URL = process.env.GIT_ADDRESS || "https://github.com/hanhk112023-jpg/pi-antigravity-gateway.git";
const BRANCH = process.env.BRANCH || "main";
const LISTEN_PORT = Number(process.env.SERVER_PORT || process.env.PORT || 25155);
const LOOPBACK_PORT = 18989;
const GW_HOST = "127.0.0.1";
const ORIGIN = `http://${GW_HOST}:${LOOPBACK_PORT}`;
const UPDATE_MS = 5 * 60 * 1000;

fs.mkdirSync(DATA, { recursive: true, mode: 0o700 });
fs.chmodSync(DATA, 0o700);

function sh(cmd, cwd = ROOT) {
  const r = spawnSync("bash", ["-lc", cmd], { encoding: "utf8", cwd });
  return { ok: r.status === 0, out: ((r.stdout || "") + (r.stderr || "")).trim() };
}
function ensureRepo() {
  if (!fs.existsSync(path.join(REPO, ".git"))) {
    console.log("[setup] cloning", REPO_URL);
    const r = sh(`git clone --branch ${BRANCH} ${REPO_URL} "${REPO}"`);
    console.log("[setup] clone:", r.ok ? "ok" : r.out.slice(-600));
  }
}
function installDeps() {
  const nm = path.join(REPO, "node_modules");
  if (!fs.existsSync(nm)) {
    console.log("[setup] npm install (gateway is zero-dep, quick)");
    const r = sh("npm install --omit=dev --no-audit --no-fund", REPO);
    console.log("[setup] npm:", r.ok ? "ok" : r.out.slice(-400));
  }
}
function head() { return sh("git rev-parse HEAD", REPO).out; }

let child = null;
let stopping = false;
function startGateway() {
  if (child) { try { child.kill("SIGTERM"); } catch {} child = null; }
  const env = {
    ...process.env,
    GATEWAY_HOME: DATA,
    GATEWAY_HOST: GW_HOST,
    GATEWAY_PORT: String(LOOPBACK_PORT),
    GATEWAY_PUBLIC_ORIGIN: process.env.GATEWAY_PUBLIC_ORIGIN || ORIGIN,
    PI_CODING_AGENT_DIR: DATA,
  };
  child = spawn(process.execPath, [path.join(REPO, "server.mjs")], { cwd: REPO, env, stdio: ["ignore", "pipe", "pipe"] });
  child.stdout.on("data", (d) => process.stdout.write(`[gw] ${d}`));
  child.stderr.on("data", (d) => process.stderr.write(`[gw:err] ${d}`));
  child.on("exit", (code) => {
    if (!stopping) { console.log("[gw] exited", code, "— restarting in 3s"); setTimeout(startGateway, 3000); }
  });
  console.log("[gw] started pid", child.pid);
}

function proxyReq(req, res) {
  const headers = { ...req.headers };
  headers.host = `${GW_HOST}:${LOOPBACK_PORT}`;
  if (headers.origin) headers.origin = ORIGIN;
  if (headers.referer) headers.referer = ORIGIN + "/";
  delete headers["accept-encoding"]; // keep SSE uncompressed
  const upstream = http.request({ hostname: GW_HOST, port: LOOPBACK_PORT, method: req.method, path: req.url, headers }, (up) => {
    res.writeHead(up.statusCode || 502, up.headers);
    up.pipe(res);
  });
  upstream.on("error", (e) => {
    if (!res.headersSent) res.writeHead(502, { "Content-Type": "application/json" });
    res.end(JSON.stringify({ error: "gateway unavailable", detail: e.message }));
  });
  req.pipe(upstream);
}
const proxy = http.createServer(proxyReq);
proxy.on("upgrade", (req, socket, headBuf) => {
  const up = http.request({ hostname: GW_HOST, port: LOOPBACK_PORT, method: req.method, path: req.url, headers: { ...req.headers, host: `${GW_HOST}:${LOOPBACK_PORT}`, origin: ORIGIN } });
  up.on("upgrade", (res, socket2, head2) => {
    socket.write("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n\r\n");
    socket2.pipe(socket); socket.pipe(socket2);
    if (head2?.length) socket.write(head2);
  });
  up.on("error", () => socket.destroy());
  up.end();
});

let lastHead = "";
function checkUpdate() {
  if (!fs.existsSync(path.join(REPO, ".git"))) return;
  const fetch = sh("git fetch origin " + BRANCH, REPO);
  if (!fetch.ok) return;
  const remote = sh(`git rev-parse origin/${BRANCH}`, REPO).out;
  const local = head();
  if (!lastHead) lastHead = local;
  if (remote && remote !== local) {
    console.log("[update] new commit", remote.slice(0, 8), "— reset + restart");
    sh(`git fetch origin ${BRANCH} && git reset --hard origin/${BRANCH}`, REPO);
    installDeps();
    lastHead = remote;
    startGateway();
  }
}

ensureRepo();
installDeps();
startGateway();
proxy.listen(LISTEN_PORT, "0.0.0.0", () => {
  console.log(`[proxy] public gateway on http://0.0.0.0:${LISTEN_PORT}/v1`);
  console.log(`[proxy] dashboard on http://0.0.0.0:${LISTEN_PORT}/`);
});
setInterval(checkUpdate, UPDATE_MS).unref();
console.log("[launcher] auto-update every", UPDATE_MS / 60000, "min; data dir", DATA);

process.on("SIGTERM", () => {
  stopping = true;
  if (child) { try { child.kill("SIGTERM"); } catch {} }
  proxy.close();
  process.exit(0);
});
