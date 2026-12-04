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
let activePlatform = null; // "meet" | "teams" | null
let activeBotName = "Vinxa AI NoteTaker";
let captionPollTimer = null;
let captionPollInFlight = false;
let speakerHistory = []; // Array<{ timeMs: number, name: string }>
let latestSpeaker = null;
let discoveredSpeakers = new Set();

const SPEAKER_HISTORY_TTL_MS = 30_000;
const SPEAKER_MATCH_WINDOW_MS = 3_000;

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
      if (parsed && parsed.type === "transcript") {
        parsed.speaker = resolveSpeakerForTranscript();
      }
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

// MARK: - Live Captions & Speaker Attribution

const CAPTION_NOISE_PATTERNS = [
  /^you$/i,
  /^captions?$/i,
  /^live captions?$/i,
  /^turn (on|off) (live )?captions?$/i,
  /^settings?$/i,
  /^english(\s*\(.*\))?$/i,
  /^auto-?detected$/i,
  /^google meet$/i,
  /^microsoft teams$/i,
  /^vinxa ai notetaker$/i,
  /^[a-z0-9]+(_[a-z0-9]+)+$/, // Material icon ligatures like arrow_downward, format_size
];

function normalizeSpeakerName(rawName) {
  if (!rawName || typeof rawName !== "string") return null;
  const cleaned = rawName.replace(/\s+/g, " ").trim();
  if (!cleaned || cleaned.length > 60) return null;

  const botLower = (activeBotName || "Vinxa AI NoteTaker").trim().toLowerCase();
  if (cleaned.toLowerCase() === botLower) return null;
  if (CAPTION_NOISE_PATTERNS.some((re) => re.test(cleaned))) return null;

  return cleaned;
}

function recordSpeakerSample(rawName) {
  const name = normalizeSpeakerName(rawName);
  if (!name) return;

  const now = Date.now();
  speakerHistory = speakerHistory.filter((entry) => now - entry.timeMs <= SPEAKER_HISTORY_TTL_MS);
  speakerHistory.push({ timeMs: now, name });

  if (name !== latestSpeaker) {
    latestSpeaker = name;
    console.log(`[bot] speaker detected: ${name}`);
  }

  if (!discoveredSpeakers.has(name)) {
    discoveredSpeakers.add(name);
    broadcast({ type: "participants", names: Array.from(discoveredSpeakers) });
  }
}

function resolveSpeakerForTranscript() {
  const now = Date.now();
  const recent = speakerHistory.filter((entry) => now - entry.timeMs <= SPEAKER_MATCH_WINDOW_MS);

  if (recent.length > 0) {
    const counts = new Map();
    const lastSeen = new Map();
    for (const entry of recent) {
      counts.set(entry.name, (counts.get(entry.name) || 0) + 1);
      lastSeen.set(entry.name, entry.timeMs);
    }

    let bestName = recent[recent.length - 1].name;
    let bestCount = -1;
    let bestTime = -1;
    for (const [name, count] of counts.entries()) {
      const time = lastSeen.get(name) || 0;
      if (count > bestCount || (count === bestCount && time > bestTime)) {
        bestName = name;
        bestCount = count;
        bestTime = time;
      }
    }
    return bestName;
  }

  if (latestSpeaker) return latestSpeaker;
  return activePlatform === "meet" ? "Google Meet" : "Teams Audio";
}

async function enableLiveCaptions(activePage, platform) {
  if (!activePage) return false;

  try {
    if (platform === "meet") {
      // Wake up Meet bottom toolbar if auto-hidden
      await activePage.mouse.move(500, 500).catch(() => {});

      const alreadyOn = activePage
        .locator(
          'button[aria-label*="Turn off captions" i], [role="button"][aria-label*="Turn off captions" i], [data-tooltip*="Turn off captions" i], [role="region"][aria-label*="Captions" i]'
        )
        .first();
      if (await alreadyOn.isVisible({ timeout: 800 }).catch(() => false)) {
        console.log("[bot] Google Meet live captions already enabled");
        return true;
      }

      const ccBtn = activePage
        .locator(
          'button[aria-label*="Turn on captions" i], [role="button"][aria-label*="Turn on captions" i], [data-tooltip*="Turn on captions" i], button[aria-label*="captions" i], [role="button"][aria-label*="captions" i]'
        )
        .first();
      if (await ccBtn.isVisible({ timeout: 2000 }).catch(() => false)) {
        await ccBtn.click();
        console.log("[bot] enabled Google Meet live captions via button");
        return true;
      }

      // Fallback: focus the call canvas and press 'c' shortcut
      await activePage.mouse.click(400, 300).catch(() => {});
      await activePage.evaluate(() => {
        const el = document.activeElement;
        if (el && /^(INPUT|TEXTAREA|SELECT)$/i.test(el.tagName)) {
          el.blur();
        }
      });
      await activePage.keyboard.press("c");
      console.log("[bot] toggled Google Meet live captions via shortcut");
      return true;
    }

    // Microsoft Teams
    const directOff = activePage
      .locator('button[aria-label*="Turn off live captions" i], button[aria-label*="Turn off captions" i]')
      .first();
    if (await directOff.isVisible({ timeout: 800 }).catch(() => false)) {
      console.log("[bot] Teams live captions already enabled");
      return;
    }

    const directCc = activePage
      .locator('button[aria-label*="Turn on live captions" i], button[aria-label*="captions" i], [data-tid="closed-captions-button"]')
      .first();
    if (await directCc.isVisible({ timeout: 1000 }).catch(() => false)) {
      const pressed = await directCc.getAttribute("aria-pressed").catch(() => null);
      if (pressed !== "true") {
        await directCc.click();
        console.log("[bot] enabled Teams live captions via toolbar button");
      }
      return;
    }

    const moreBtn = activePage
      .locator('button[aria-label*="More" i], [data-tid="calling-more-button"], #calling-more-button')
      .first();
    if (await moreBtn.isVisible({ timeout: 1500 }).catch(() => false)) {
      await moreBtn.click();

      const langMenu = activePage
        .locator('[role="menuitem"]:has-text("Language and speech"), button:has-text("Language and speech"), text="Language and speech"')
        .first();
      if (await langMenu.isVisible({ timeout: 2000 }).catch(() => false)) {
        await langMenu.hover().catch(() => {});
        await langMenu.click().catch(() => {});
      }

      const turnOnCaptions = activePage
        .locator(
          '[role="menuitem"]:has-text("Turn on live captions"), [role="menuitem"]:has-text("Live captions"), [data-tid="closed-captions-button"], button:has-text("Turn on live captions")'
        )
        .first();
      if (await turnOnCaptions.isVisible({ timeout: 2000 }).catch(() => false)) {
        await turnOnCaptions.click();
        console.log("[bot] enabled Teams live captions via More menu");
        return;
      }

      // Close menu gracefully if org disabled captions
      await activePage.keyboard.press("Escape").catch(() => {});
      console.log("[bot] Teams live captions option unavailable (possibly disabled by org)");
    }
  } catch (err) {
    console.log(`[bot] enableLiveCaptions skipped: ${err.message}`);
  }
}

function startCaptionSpeakerTracker(activePage, platform) {
  if (captionPollTimer) {
    clearInterval(captionPollTimer);
    captionPollTimer = null;
  }
  captionPollInFlight = false;
  let captionRetryCount = 0;
  let lastCaptionRetryAt = Date.now();
  let loggedCaptionRegionFound = false;

  captionPollTimer = setInterval(async () => {
    if (!activePage || botState !== "in_call" || captionPollInFlight) return;
    captionPollInFlight = true;
    try {
      const result = await activePage.evaluate(({ plat, botName }) => {
        const botLower = (botName || "Vinxa AI NoteTaker").trim().toLowerCase();
        const isNoise = (txt) => {
          if (!txt || txt.length > 55) return true;
          const low = txt.toLowerCase();
          if (low === botLower || low === "you" || low === "captions" || low === "live captions") return true;
          if (/^(turn (on|off)|settings|english|auto-?detected|format_size|arrow_downward|closed_caption)/i.test(low)) return true;
          if (/^[a-z0-9]+(_[a-z0-9]+)+$/.test(txt)) return true;
          return false;
        };

        if (plat === "meet") {
          const region =
            document.querySelector('[role="region"][aria-label*="Captions" i]') ||
            document.querySelector('[aria-label*="Captions" i][role="region"]') ||
            document.querySelector(".a4cQT") ||
            document.querySelector('[jsname="tgaKEf"]');

          if (region) {
            // 1. Known Meet speaker name classes
            const authorEls = region.querySelectorAll(
              '.NWpY1d, .KcIKyf, .zs7s8d, [data-sender-name], [class*="speaker" i]'
            );
            for (let i = authorEls.length - 1; i >= 0; i--) {
              const txt = (authorEls[i].textContent || "").replace(/\s+/g, " ").trim();
              if (!isNoise(txt)) return { speaker: txt, hasRegion: true, source: "captions-class" };
            }

            // 2. Avatar-anchored extraction: Meet renders speaker avatar <img> beside their name
            const imgs = region.querySelectorAll("img");
            for (let i = imgs.length - 1; i >= 0; i--) {
              const img = imgs[i];
              const candidates = [
                img.nextElementSibling,
                img.parentElement?.nextElementSibling,
                img.parentElement,
                img.parentElement?.parentElement,
              ];
              for (const el of candidates) {
                if (!el) continue;
                // Check direct text or short leaf span/div inside candidate
                const leaves = el.querySelectorAll("span, div");
                for (const leaf of leaves) {
                  if (leaf.closest("button, [role='button'], i, .material-icons, .google-symbols")) continue;
                  if (leaf.children.length === 0) {
                    const txt = (leaf.textContent || "").replace(/\s+/g, " ").trim();
                    if (!isNoise(txt)) {
                      return { speaker: txt, hasRegion: true, source: "captions-avatar" };
                    }
                  }
                }
                const directTxt = (el.textContent || "").replace(/\s+/g, " ").trim();
                if (!isNoise(directTxt) && directTxt.length <= 40) {
                  return { speaker: directTxt, hasRegion: true, source: "captions-avatar-direct" };
                }
              }
            }

            // 3. Structural leaf walk inside caption region (skip buttons/icons)
            const leaves = region.querySelectorAll("span, div");
            const validLeaves = [];
            for (const el of leaves) {
              if (el.children.length > 0) continue;
              if (el.closest("button, [role='button'], [role='menu'], i, .material-icons, .google-symbols")) continue;
              const txt = (el.textContent || "").replace(/\s+/g, " ").trim();
              if (txt) validLeaves.push(txt);
            }
            // In Meet captions, each turn has [SpeakerName, UtteranceText]. Walk backwards to find a short label before longer text.
            for (let i = validLeaves.length - 2; i >= 0; i--) {
              const candidate = validLeaves[i];
              const nextTxt = validLeaves[i + 1] || "";
              if (!isNoise(candidate) && candidate.length <= 35 && nextTxt.length >= candidate.length) {
                return { speaker: candidate, hasRegion: true, source: "captions-leaf" };
              }
            }
          }

          // 4. Fallback: Meet active-speaker participant tile or 1-on-1 remote participant
          const tiles = Array.from(document.querySelectorAll("[data-participant-id], [data-requested-participant-id]"));
          const remoteNames = [];
          for (const tile of tiles) {
            const nameEl = tile.querySelector('[data-self-name], .zWGUib, .cS7aqe, .XEazBc');
            const tileName = (nameEl?.textContent || tile.getAttribute("data-self-name") || "").replace(/\s+/g, " ").trim();
            if (!tileName || isNoise(tileName)) continue;
            remoteNames.push(tileName);

            const isSpeaking =
              tile.getAttribute("data-is-speaking") === "true" ||
              !!tile.querySelector('[aria-label*="is speaking" i], [data-is-speaking="true"], .IisKdb, .kssMZb');
            if (isSpeaking) {
              return { speaker: tileName, hasRegion: !!region, source: "tile-speaking" };
            }
          }
          // If there's only 1 other participant in the call, attribute to them when captions aren't parsed yet
          const uniqueRemote = Array.from(new Set(remoteNames));
          if (uniqueRemote.length === 1) {
            return { speaker: uniqueRemote[0], hasRegion: !!region, source: "tile-1on1" };
          }

          return { speaker: null, hasRegion: !!region, source: null };
        }

        // Microsoft Teams
        const container =
          document.querySelector('[data-tid="closed-caption-renderer"]') ||
          document.querySelector('[data-tid="closed-caption-v2-wrapper"]') ||
          document.querySelector('[data-tid="closed-captions-container"]') ||
          document.querySelector('[role="region"][aria-label*="caption" i]');
        if (!container) return { speaker: null, hasRegion: false, source: null };

        const authorEls = container.querySelectorAll(
          '[data-tid="author"], [data-tid="closed-caption-author"], .ui-chat__message__author, [class*="author" i], [class*="speaker" i]'
        );
        for (let i = authorEls.length - 1; i >= 0; i--) {
          const txt = (authorEls[i].textContent || "").replace(/\s+/g, " ").trim();
          if (!isNoise(txt)) return { speaker: txt, hasRegion: true, source: "teams-captions" };
        }
        return { speaker: null, hasRegion: true, source: null };
      }, { plat: platform, botName: activeBotName });

      if (result?.hasRegion && !loggedCaptionRegionFound) {
        loggedCaptionRegionFound = true;
        console.log(`[bot] live captions region detected (${platform})`);
      }

      // If captions region hasn't appeared yet, retry enabling captions a few times
      if (!result?.hasRegion && captionRetryCount < 3 && Date.now() - lastCaptionRetryAt > 4000) {
        captionRetryCount += 1;
        lastCaptionRetryAt = Date.now();
        console.log(`[bot] captions region not visible yet, retrying enableLiveCaptions (${captionRetryCount}/3)...`);
        enableLiveCaptions(activePage, platform).catch(() => {});
      }

      if (result?.speaker) {
        recordSpeakerSample(result.speaker);
      }
    } catch {
      // Ignore transient DOM evaluation errors during navigation/teardown
    } finally {
      captionPollInFlight = false;
    }
  }, 350);
}

// MARK: - Playwright Teams Automation

async function cleanupSession() {
  if (statePollTimer) {
    clearInterval(statePollTimer);
    statePollTimer = null;
  }
  if (captionPollTimer) {
    clearInterval(captionPollTimer);
    captionPollTimer = null;
  }
  captionPollInFlight = false;
  speakerHistory = [];
  latestSpeaker = null;
  discoveredSpeakers.clear();
  activePlatform = null;
  stopTranscriber();

  if (page) {
    try {
      const leaveBtn = page
        .locator(
          'button[aria-label*="Leave call" i], button[aria-label*="Leave" i], button[id="hangup-button"]'
        )
        .first();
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
    // Microsoft Teams
    '[data-tid="toggle-video"]',
    '[aria-label*="Turn camera off" i]',
    'input[type="checkbox"][aria-label*="Camera" i]',
    '[role="switch"][aria-label*="Camera" i]',
    '[data-tid="toggle-mute"]',
    '[aria-label*="Mute microphone" i]',
    '[aria-label="Mute" i]',
    'input[type="checkbox"][aria-label*="Microphone" i]',
    '[role="switch"][aria-label*="Microphone" i]',
    // Google Meet
    '[aria-label*="Turn off camera" i]',
    '[aria-label*="Turn off microphone" i]',
    '[data-is-muted="false"][aria-label*="camera" i]',
    '[data-is-muted="false"][aria-label*="microphone" i]',
  ];

  for (const selector of selectors) {
    try {
      const toggle = activePage.locator(selector).first();
      if (!(await toggle.isVisible({ timeout: 400 }))) continue;

      const label = (await toggle.getAttribute("aria-label")) || "";
      const pressed = await toggle.getAttribute("aria-pressed");
      const checked = await toggle.getAttribute("aria-checked");
      const isMuted = await toggle.getAttribute("data-is-muted");
      const isCheckedProp = await toggle.isChecked().catch(() => false);

      const explicitlySaysTurnOff =
        /turn camera off|turn off camera|mute microphone|turn off microphone|^mute$/i.test(
          label.trim()
        );

      if (
        explicitlySaysTurnOff ||
        isMuted === "false" ||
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

async function joinGoogleMeet(activePage, meetingUrl, botName) {
  await activePage.goto(meetingUrl, { waitUntil: "domcontentloaded", timeout: 45000 });

  // Dismiss any "Got it" / mic-camera permission info dialogs if shown.
  for (const label of ["Got it", "Continue without microphone and camera", "Dismiss"]) {
    try {
      const btn = activePage.locator(`button:has-text("${label}")`).first();
      if (await btn.isVisible({ timeout: 2500 })) {
        await btn.click();
      }
    } catch {
      // Optional dialog
    }
  }

  // Fill guest name input if unauthenticated.
  try {
    const nameInput = activePage
      .locator('input[placeholder*="name" i], input[aria-label*="Your name" i]')
      .first();
    if (await nameInput.isVisible({ timeout: 4000 })) {
      await nameInput.fill(botName || "Vinxa AI NoteTaker");
    }
  } catch {
    // Signed-in Google account doesn't show guest name input
  }

  // Ensure both camera and microphone are OFF before joining.
  await ensureMediaOff(activePage);
  try {
    const unmutedCam = activePage.locator('[aria-label*="Turn off camera" i], [data-is-muted="false"][aria-label*="camera" i]').first();
    if (await unmutedCam.isVisible({ timeout: 400 })) {
      await activePage.keyboard.press("Meta+e");
    }
    const unmutedMic = activePage.locator('[aria-label*="Turn off microphone" i], [data-is-muted="false"][aria-label*="microphone" i]').first();
    if (await unmutedMic.isVisible({ timeout: 400 })) {
      await activePage.keyboard.press("Meta+d");
    }
  } catch {
    // Ignore shortcut fallback
  }

  // Check if Google Meet blocked unauthenticated / automated join.
  try {
    const blocked = activePage.locator('text="You can\'t join this video call"').first();
    if (await blocked.isVisible({ timeout: 2000 })) {
      throw new Error(
        "Google Meet blocked the join. Sign into a Google account once in the bot browser (open http://localhost:8787/login) or check host admission settings."
      );
    }
  } catch (err) {
    if (err.message?.includes("Google Meet blocked")) throw err;
  }

  // Click "Ask to join" or "Join now"
  const joinBtn = activePage
    .locator('button:has-text("Ask to join"), button:has-text("Join now")')
    .first();
  await joinBtn.waitFor({ state: "visible", timeout: 20000 });
  await joinBtn.click();

  setBotState("lobby", "Waiting in lobby...");
  callStartTime = Date.now();

  // Poll for in-call state (presence of Google Meet Leave call button).
  statePollTimer = setInterval(async () => {
    if (!page) return;
    try {
      const leaveBtn = page.locator('button[aria-label*="Leave call" i]').first();
      if (await leaveBtn.isVisible({ timeout: 500 })) {
        if (botState !== "in_call") {
          setBotState("in_call", "Listening in Google Meet");
          await ensureMediaOff(page);
          enableLiveCaptions(page, "meet").catch(() => {});
          startCaptionSpeakerTracker(page, "meet");
          startTranscriber();
        }
      }
    } catch {
      // Ignore transient poll errors
    }
  }, 2000);
}

async function joinTeamsFlow(activePage, meetingUrl, botName) {
  await activePage.goto(meetingUrl, { waitUntil: "domcontentloaded", timeout: 45000 });

  // Click "Continue on this browser" if Teams shows the launcher prompt.
  const continueBtn = activePage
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
  const nameInput = activePage
    .locator('input[placeholder*="name" i], input[data-tid="prejoin-display-name-input"]')
    .first();
  await nameInput.waitFor({ state: "visible", timeout: 25000 });
  await nameInput.fill(botName || "Vinxa AI NoteTaker");

  // Ensure camera & mic toggles are OFF before joining.
  await ensureMediaOff(activePage);

  // Click "Join now"
  const joinBtn = activePage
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
          enableLiveCaptions(page, "teams").catch(() => {});
          startCaptionSpeakerTracker(page, "teams");
          startTranscriber();
        }
      }
    } catch {
      // Ignore transient poll errors
    }
  }, 2000);
}

async function launchBotContext() {
  fs.mkdirSync(PROFILE_DIR, { recursive: true });
  const options = {
    headless: process.env.HEADLESS === "true",
    permissions: ["microphone"],
    ignoreDefaultArgs: ["--enable-automation"],
    args: [
      "--use-fake-ui-for-media-stream",
      "--disable-blink-features=AutomationControlled",
      "--disable-notifications",
    ],
  };

  try {
    return await chromium.launchPersistentContext(PROFILE_DIR, {
      ...options,
      channel: "chrome",
    });
  } catch {
    return await chromium.launchPersistentContext(PROFILE_DIR, options);
  }
}

async function joinMeeting(meetingUrl, botName) {
  await cleanupSession();
  activeBotName = botName || "Vinxa AI NoteTaker";
  activePlatform = /meet\.google\.com/i.test(meetingUrl) ? "meet" : "teams";
  setBotState("joining", "Launching browser...");

  try {
    browserContext = await launchBotContext();
    page = browserContext.pages()[0] || (await browserContext.newPage());

    if (activePlatform === "meet") {
      await joinGoogleMeet(page, meetingUrl, botName);
    } else {
      await joinTeamsFlow(page, meetingUrl, botName);
    }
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

app.get("/login", async (_req, res) => {
  try {
    await cleanupSession();
    browserContext = await launchBotContext();
    page = browserContext.pages()[0] || (await browserContext.newPage());
    await page.goto("https://accounts.google.com", { waitUntil: "domcontentloaded" });
    res.send("Google sign-in opened in bot Chrome. Sign in once, then call /leave or join a meeting.");
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.post("/join", async (req, res) => {
  const { url, botName } = req.body || {};
  if (!url || typeof url !== "string") {
    return res.status(400).json({ error: "Missing meeting URL." });
  }

  res.json({ ok: true, botState: "joining" });

  joinMeeting(url, botName || "Vinxa AI NoteTaker").catch(() => {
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
