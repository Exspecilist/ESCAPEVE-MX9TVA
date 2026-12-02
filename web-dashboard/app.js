// Vinxa Laptop Companion Web Dashboard — Zero-Knowledge E2EE Client (Web Crypto API)

const PBKDF2_ITERATIONS = 100000;
const PROFANITY_REGEX =
  /\b(fuck|shit|bitch|asshole|bastard|dick|cock|pussy|cunt|whore|slut|bullshit|motherfucker|goddamn|damn|crap|piss|twat|wanker|prick|douche|douchebag|jackass|dumbass|fag|faggot)(?:s|es|ed|ing|er|ers|head|heads|bag|bags|hole|holes)?\b/gi;

let apiBaseUrl = localStorage.getItem("vinxa.apiUrl") || "http://localhost:7071";
let accountId = localStorage.getItem("vinxa.accountId") || "";
let masterKey = null;
let decryptedSessions = [];
let currentAudioObjectUrl = null;

// MARK: - DOM Elements

const unlockView = document.getElementById("unlockView");
const dashboardView = document.getElementById("dashboardView");
const unlockForm = document.getElementById("unlockForm");
const apiUrlInput = document.getElementById("apiUrlInput");
const accountIdInput = document.getElementById("accountIdInput");
const pinInput = document.getElementById("pinInput");
const unlockError = document.getElementById("unlockError");
const refreshBtn = document.getElementById("refreshBtn");
const lockBtn = document.getElementById("lockBtn");
const sessionsList = document.getElementById("sessionsList");
const sessionCount = document.getElementById("sessionCount");

apiUrlInput.value = apiBaseUrl;
accountIdInput.value = accountId;

// MARK: - Base64 & Crypto Helpers

function base64ToBytes(b64) {
  const bin = atob(b64);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
  return bytes;
}

function concatBytes(a, b) {
  const out = new Uint8Array(a.length + b.length);
  out.set(a, 0);
  out.set(b, a.length);
  return out;
}

async function unwrapMasterKey(pin, keyBundle) {
  const enc = new TextEncoder();
  const pinKey = await crypto.subtle.importKey(
    "raw",
    enc.encode(pin),
    "PBKDF2",
    false,
    ["deriveKey"]
  );

  const saltBytes = base64ToBytes(keyBundle.salt);
  const wrappingKey = await crypto.subtle.deriveKey(
    {
      name: "PBKDF2",
      salt: saltBytes,
      iterations: PBKDF2_ITERATIONS,
      hash: "SHA-256",
    },
    pinKey,
    { name: "AES-GCM", length: 256 },
    false,
    ["decrypt"]
  );

  const nonceBytes = base64ToBytes(keyBundle.nonce);
  const cipherBytes = base64ToBytes(keyBundle.wrappedKey);
  const tagBytes = base64ToBytes(keyBundle.tag);
  const combined = concatBytes(cipherBytes, tagBytes);

  const rawMasterKey = await crypto.subtle.decrypt(
    { name: "AES-GCM", iv: nonceBytes },
    wrappingKey,
    combined
  );

  return crypto.subtle.importKey(
    "raw",
    rawMasterKey,
    { name: "AES-GCM", length: 256 },
    false,
    ["decrypt"]
  );
}

async function decryptSessionRecord(record) {
  const nonceBytes = base64ToBytes(record.nonce);
  const cipherBytes = base64ToBytes(record.ciphertext);
  const tagBytes = base64ToBytes(record.tag);
  const combined = concatBytes(cipherBytes, tagBytes);

  const plaintextBuf = await crypto.subtle.decrypt(
    { name: "AES-GCM", iv: nonceBytes },
    masterKey,
    combined
  );

  const json = JSON.parse(new TextDecoder().decode(plaintextBuf));
  return {
    id: record.id,
    hasAudio: Boolean(record.hasAudio),
    ...json,
  };
}

async function decryptAudioBuffer(encryptedBuffer) {
  const bytes = new Uint8Array(encryptedBuffer);
  const nonce = bytes.slice(0, 12);
  const cipherAndTag = bytes.slice(12);
  return crypto.subtle.decrypt(
    { name: "AES-GCM", iv: nonce },
    masterKey,
    cipherAndTag
  );
}

// MARK: - Censor Helper

function censorText(text, mode) {
  if (!text || !mode || mode === "off") return text || "";
  return text.replace(PROFANITY_REGEX, (word) => {
    if (mode === "redacted") return "[REDACTED]";
    const stars = "*".repeat(Math.max(3, word.length - 1));
    return word[0] + stars;
  });
}

function formatDuration(sec) {
  const total = Math.max(0, Math.floor(sec || 0));
  const m = String(Math.floor(total / 60)).padStart(2, "0");
  const s = String(total % 60).padStart(2, "0");
  return `${m}:${s}`;
}

// MARK: - Flows

unlockForm.addEventListener("submit", async (e) => {
  e.preventDefault();
  unlockError.classList.add("hidden");

  apiBaseUrl = apiUrlInput.value.trim().replace(/\/+$/, "");
  accountId = accountIdInput.value.trim();
  const pin = pinInput.value;

  localStorage.setItem("vinxa.apiUrl", apiBaseUrl);
  localStorage.setItem("vinxa.accountId", accountId);

  try {
    const keyRes = await fetch(`${apiBaseUrl}/api/keys?accountId=${encodeURIComponent(accountId)}`);
    if (!keyRes.ok) {
      throw new Error(`Key lookup failed (HTTP ${keyRes.status}). Initialize E2EE key in Vinxa iOS Settings first.`);
    }
    const keyBundle = await keyRes.json();
    masterKey = await unwrapMasterKey(pin, keyBundle);

    unlockView.classList.add("hidden");
    dashboardView.classList.remove("hidden");
    refreshBtn.classList.remove("hidden");
    lockBtn.classList.remove("hidden");
    pinInput.value = "";

    await loadSessions();
  } catch (err) {
    unlockError.textContent = err.message || "Failed to unlock Master Key. Check your PIN.";
    unlockError.classList.remove("hidden");
  }
});

async function loadSessions() {
  const res = await fetch(`${apiBaseUrl}/api/sessions?accountId=${encodeURIComponent(accountId)}`);
  if (!res.ok) throw new Error(`Failed to fetch sessions (HTTP ${res.status})`);
  const data = await res.json();

  decryptedSessions = [];
  for (const record of data.sessions || []) {
    try {
      const dec = await decryptSessionRecord(record);
      decryptedSessions.push(dec);
    } catch {
      // Skip records encrypted with a different key
    }
  }

  sessionCount.textContent = String(decryptedSessions.length);
  renderSessionList();
}

function renderSessionList() {
  sessionsList.innerHTML = "";
  for (const s of decryptedSessions) {
    const btn = document.createElement("button");
    btn.className = "session-item";
    btn.innerHTML = `
      <div class="session-item-title">${escapeHtml(s.title || "Untitled Meeting")}</div>
      <div class="session-item-meta">${new Date(s.createdAt).toLocaleString()} · ${formatDuration(s.duration)}</div>
    `;
    btn.addEventListener("click", () => {
      document.querySelectorAll(".session-item").forEach((el) => el.classList.remove("active"));
      btn.classList.add("active");
      showSessionDetail(s);
    });
    sessionsList.appendChild(btn);
  }
}

async function showSessionDetail(session) {
  document.getElementById("emptyDetail").classList.add("hidden");
  document.getElementById("meetingDetail").classList.remove("hidden");

  const mode = session.censorModeRaw || "masked";
  document.getElementById("detailTitle").textContent = session.title || "Meeting";
  document.getElementById("detailMeta").textContent =
    `${new Date(session.createdAt).toLocaleString()} · ${formatDuration(session.duration)}`;

  const cleanBadge = document.getElementById("detailCleanBadge");
  if (mode !== "off") {
    cleanBadge.textContent = `Clean: ${mode}`;
    cleanBadge.classList.remove("hidden");
  } else {
    cleanBadge.classList.add("hidden");
  }

  document.getElementById("detailSummary").textContent =
    censorText(session.summaryText || "No summary generated yet.", mode);

  const decisionsBlock = document.getElementById("decisionsBlock");
  const decisionsList = document.getElementById("detailDecisions");
  decisionsList.innerHTML = "";
  if (session.decisions?.length) {
    decisionsBlock.classList.remove("hidden");
    for (const d of session.decisions) {
      const li = document.createElement("li");
      li.textContent = censorText(d, mode);
      decisionsList.appendChild(li);
    }
  } else {
    decisionsBlock.classList.add("hidden");
  }

  const actionsBlock = document.getElementById("actionItemsBlock");
  const actionsList = document.getElementById("detailActionItems");
  actionsList.innerHTML = "";
  if (session.actionItems?.length) {
    actionsBlock.classList.remove("hidden");
    for (const a of session.actionItems) {
      const li = document.createElement("li");
      li.textContent = censorText(a, mode);
      actionsList.appendChild(li);
    }
  } else {
    actionsBlock.classList.add("hidden");
  }

  const transcriptEl = document.getElementById("detailTranscript");
  transcriptEl.innerHTML = "";
  for (const line of session.lines || []) {
    const row = document.createElement("div");
    row.className = "transcript-row";
    row.innerHTML = `
      <div class="transcript-ts">${formatDuration(line.timestamp)}</div>
      <div>
        ${line.speaker ? `<div class="transcript-speaker">${escapeHtml(line.speaker)}</div>` : ""}
        <div>${escapeHtml(censorText(line.text, mode))}</div>
      </div>
    `;
    transcriptEl.appendChild(row);
  }

  // Audio playback
  const audioSection = document.getElementById("audioSection");
  const audioPlayer = document.getElementById("audioPlayer");
  if (currentAudioObjectUrl) {
    URL.revokeObjectURL(currentAudioObjectUrl);
    currentAudioObjectUrl = null;
  }

  if (session.hasAudio) {
    audioSection.classList.remove("hidden");
    try {
      const urlRes = await fetch(
        `${apiBaseUrl}/api/sessions/${encodeURIComponent(session.id)}/audio-url?accountId=${encodeURIComponent(accountId)}`
      );
      if (urlRes.ok) {
        const { audioReadUrl } = await urlRes.json();
        const blobRes = await fetch(audioReadUrl);
        const encBuf = await blobRes.arrayBuffer();
        const decBuf = await decryptAudioBuffer(encBuf);
        const audioBlob = new Blob([decBuf], { type: "audio/mp4" });
        currentAudioObjectUrl = URL.createObjectURL(audioBlob);
        audioPlayer.src = currentAudioObjectUrl;
      }
    } catch {
      audioSection.classList.add("hidden");
    }
  } else {
    audioSection.classList.add("hidden");
  }
}

refreshBtn.addEventListener("click", () => loadSessions());
lockBtn.addEventListener("click", () => {
  masterKey = null;
  decryptedSessions = [];
  if (currentAudioObjectUrl) URL.revokeObjectURL(currentAudioObjectUrl);
  dashboardView.classList.add("hidden");
  refreshBtn.classList.add("hidden");
  lockBtn.classList.add("hidden");
  unlockView.classList.remove("hidden");
});

function escapeHtml(str) {
  return String(str)
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;");
}
