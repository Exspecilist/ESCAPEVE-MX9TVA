import express from "express";
import fs from "node:fs";
import http from "node:http";
import path from "node:path";
import { spawn } from "node:child_process";
import readline from "node:readline";
import { fileURLToPath } from "node:url";
import { chromium } from "playwright";
import { WebSocketServer } from "ws";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PORT = Number(process.env.PORT || 8787);
const PROFILE_DIR = path.join(__dirname, ".chrome-profile");

function resolvePythonBin() {
  if (process.env.PYTHON_BIN) return process.env.PYTHON_BIN;
  const candidates = [
    path.join(__dirname, ".venv", "bin", "python3"),
    path.join(__dirname, ".venv", "bin", "python"),
    "/opt/homebrew/bin/python3",
    "/usr/local/bin/python3",
    "/usr/bin/python3",
  ];
  return candidates.find((p) => fs.existsSync(p)) || "python3";
}

const PYTHON_BIN = resolvePythonBin();

const app = express();
app.use(express.json());

const server = http.createServer(app);
const wss = new WebSocketServer({ server, path: "/ws/transcript" });

let botState = "idle"; // idle | joining | lobby | in_call | error
let browserContext = null;
let page = null;
let transcriberProc = null;
let callStartTime = null;
let statePollTimer = null;

// MARK: - WebSocket Broadcasting

function broadcast(payload) {
  const raw = JSON.stringify(payload);
  for (const client of wss.clients) {
    if (client.readyState === 1) {
      client.send(raw);
    }
  }
}

function setBotState(nextState, detail = null) {
  botState = nextState;
  broadcast({
    type: "status",
    botState,
    detail,
    timestamp: callStartTime ? (Date.now() - callStartTime) / 1000 : 0,
  });
}

wss.on("connection", (ws) => {
  ws.send(
    JSON.stringify({
      type: "status",
      botState,
      timestamp: callStartTime ? (Date.now() - callStartTime) / 1000 : 0,
    })
  );
});

// MARK: - Transcriber Process

function startTranscriber() {
  if (transcriberProc) return;

  const args = ["transcriber.py"];
  if (process.env.AUDIO_DEVICE) {
    args.push("--device", process.env.AUDIO_DEVICE);
  }

  const childEnv = { ...process.env, HF_HUB_DISABLE_IMPLICIT_TOKEN: "1" };
  delete childEnv.HF_TOKEN;
  delete childEnv.HUGGING_FACE_HUB_TOKEN;

  transcriberProc = spawn(PYTHON_BIN, args, {
    cwd: __dirname,
    env: childEnv,
    stdio: ["ignore", "pipe", "pipe"],
  });

  transcriberProc.on("error", (err) => {
    console.error(`[transcriber] failed to start (${PYTHON_BIN}):`, err.message);
    setBotState("error", `Transcriber failed to start: ${err.message}`);
    transcriberProc = null;
  });

  const rl = readline.createInterface({ input: transcriberProc.stdout });
  rl.on("line", (line) => {
    const trimmed = line.trim();
    if (!trimmed) return;
    try {
      const parsed = JSON.parse(trimmed);
      broadcast(parsed);
    } catch {
      // Ignore non-JSON log lines
    }
  });

  transcriberProc.stderr.on("data", (chunk) => {
    const msg = chunk.toString().trim();
    if (msg) console.log(`[transcriber] ${msg}`);
  });

  transcriberProc.on("exit", (code) => {
    console.log(`[transcriber] exited with code ${code}`);
    transcriberProc = null;
  });
}

function stopTranscriber() {
  if (!transcriberProc) return;
  transcriberProc.kill("SIGTERM");
  transcriberProc = null;
}

// MARK: - Playwright Teams Automation

async function cleanupSession() {
  if (statePollTimer) {
    clearInterval(statePollTimer);
    statePollTimer = null;
  }
  stopTranscriber();

  if (page) {
    try {
      const leaveBtn = page.locator('button[aria-label*="Leave"], button[id="hangup-button"]').first();
      if (await leaveBtn.isVisible({ timeout: 1000 })) {
        await leaveBtn.click();
      }
    } catch {
      // Best-effort leave
    }
  }

  if (browserContext) {
    try {
      await browserContext.close();
    } catch {
      // Ignore close error
    }
    browserContext = null;
    page = null;
  }

  callStartTime = null;
  setBotState("idle");
}

async function ensureMediaOff(activePage) {
  const selectors = [
    '[data-tid="toggle-video"]',
    '[aria-label*="Turn camera off" i]',
    'input[type="checkbox"][aria-label*="Camera" i]',
    '[role="switch"][aria-label*="Camera" i]',
    '[data-tid="toggle-mute"]',
    '[aria-label*="Mute microphone" i]',
    '[aria-label="Mute" i]',
    'input[type="checkbox"][aria-label*="Microphone" i]',
    '[role="switch"][aria-label*="Microphone" i]',
  ];

  for (const selector of selectors) {
    try {
      const toggle = activePage.locator(selector).first();
      if (!(await toggle.isVisible({ timeout: 500 }))) continue;

      const label = (await toggle.getAttribute("aria-label")) || "";
      const pressed = await toggle.getAttribute("aria-pressed");
      const checked = await toggle.getAttribute("aria-checked");
      const isCheckedProp = await toggle.isChecked().catch(() => false);

      const explicitlySaysTurnOff =
        /turn camera off|mute microphone|^mute$/i.test(label.trim());

      if (
        explicitlySaysTurnOff ||
        pressed === "true" ||
        checked === "true" ||
        isCheckedProp
      ) {
        await toggle.click();
      }
    } catch {
      // Optional toggle
    }
  }
}

async function joinTeamsMeeting(meetingUrl, botName) {
  await cleanupSession();
  setBotState("joining", "Launching browser...");

  try {
    fs.mkdirSync(PROFILE_DIR, { recursive: true });
    browserContext = await chromium.launchPersistentContext(PROFILE_DIR, {
      headless: process.env.HEADLESS === "true",
      permissions: ["microphone"],
      args: [
        "--use-fake-ui-for-media-stream",
        "--disable-notifications",
      ],
    });
    page = browserContext.pages()[0] || (await browserContext.newPage());

    await page.goto(meetingUrl, { waitUntil: "domcontentloaded", timeout: 45000 });

    // Click "Continue on this browser" if Teams shows the launcher prompt.
    const continueBtn = page
      .locator(
        'button:has-text("Continue on this browser"), a:has-text("Continue on this browser"), [data-tid="joinOnWeb"]'
      )
      .first();
    try {
      await continueBtn.waitFor({ state: "visible", timeout: 8000 });
      await continueBtn.click();
    } catch {
      // Already on web pre-join screen
    }

    // Wait for name input on pre-join screen.
    const nameInput = page
      .locator('input[placeholder*="name" i], input[data-tid="prejoin-display-name-input"]')
      .first();
    await nameInput.waitFor({ state: "visible", timeout: 25000 });
    await nameInput.fill(botName || "Vinxa AI NoteTaker");

    // Ensure camera & mic toggles are OFF before joining.
    await ensureMediaOff(page);

    // Click "Join now"
    const joinBtn = page
      .locator('button:has-text("Join now"), button[data-tid="prejoin-join-button"]')
      .first();
    await joinBtn.waitFor({ state: "visible", timeout: 10000 });
    await joinBtn.click();

    setBotState("lobby", "Waiting in lobby...");
    callStartTime = Date.now();

    // Poll for in-call state (presence of Leave / Hangup button).
    statePollTimer = setInterval(async () => {
      if (!page) return;
      try {
        const leaveBtn = page
          .locator('button[aria-label*="Leave" i], button[id="hangup-button"], [data-tid="call-hangup"]')
          .first();
        if (await leaveBtn.isVisible({ timeout: 500 })) {
          if (botState !== "in_call") {
            setBotState("in_call", "Listening in Teams");
            await ensureMediaOff(page);
            startTranscriber();
          }
        }
      } catch {
        // Ignore transient poll errors
      }
    }, 2000);
  } catch (err) {
    console.error("[bot] join error:", err);
    setBotState("error", err.message || "Failed to join meeting");
    throw err;
  }
}

// MARK: - HTTP Endpoints

app.get("/health", (_req, res) => {
  res.json({ status: "ok", botState });
});

app.post("/join", async (req, res) => {
  const { url, botName } = req.body || {};
  if (!url || typeof url !== "string") {
    return res.status(400).json({ error: "Missing Teams meeting URL." });
  }

  res.json({ ok: true, botState: "joining" });

  joinTeamsMeeting(url, botName || "Vinxa AI NoteTaker").catch(() => {
    // Error state already broadcast over WebSocket
  });
});

app.post("/leave", async (_req, res) => {
  await cleanupSession();
  res.json({ ok: true, botState: "idle" });
});

server.listen(PORT, "0.0.0.0", () => {
  console.log(`Vinxa Teams Bot listening on http://0.0.0.0:${PORT}`);
});
