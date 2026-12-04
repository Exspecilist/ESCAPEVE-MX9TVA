# Vinxa Teams Bot — Complete Setup & Run Guide

This guide covers everything needed to install, configure, start, stop, and troubleshoot the free **Vinxa AI NoteTaker** companion bot (`teams-bot/`) on macOS.

---

## 1. Prerequisites (macOS)

- **Homebrew**
- **Node.js 18+** (tested with v22)
- **Python 3.10+**
- **BlackHole 2ch** (free virtual audio driver)

---

## 2. One-Time Installation

### Step A: Install BlackHole 2ch
```bash
brew install blackhole-2ch
```

### Step B: Install Node.js & Playwright Dependencies
```bash
cd "/Volumes/Ansh SSD/Vinxa-ios/teams-bot"
npm install
npx playwright install chromium
```

### Step C: Install Python Virtual Environment & Whisper Dependencies
```bash
cd "/Volumes/Ansh SSD/Vinxa-ios/teams-bot"
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

> **Note:** On the first meeting run, `mlx-whisper` automatically downloads `mlx-community/whisper-base.en-mlx` (~145 MB) anonymously and runs on your Apple Silicon GPU.

---

## 3. macOS Audio Routing Setup (One-Time)

1. Open **Audio MIDI Setup** (Spotlight → `Audio MIDI Setup`).
2. Click **`+`** (bottom-left) → **Create Multi-Output Device**.
3. Check **BlackHole 2ch** (and **MacBook Speakers** / **Headphones** if you also want to hear the call).
4. Open **macOS System Settings → Sound → Output**:
   - **Recommended (Zero Echo):** Select **BlackHole 2ch** only, and join the Teams call from your iPhone or another device.
   - **Same-Mac Listening:** Select your **Multi-Output Device** and wear headphones (mute your desktop Teams app speaker so audio doesn't play twice).

---

## 4. Starting & Stopping the Bot

### Find Your Mac's Local IP Address
Make sure your iPhone and Mac are on the **same Wi-Fi** (or connect your Mac to your iPhone's Personal Hotspot):
```bash
ipconfig getifaddr en0
```
*(Example output: `192.168.1.11` → your server URL in `VinxaApp` is `http://192.168.1.11:8787`.)*

### Start the Bot Server
```bash
cd "/Volumes/Ansh SSD/Vinxa-ios/teams-bot"
node bot.js
```
You should see:
```text
Vinxa Teams Bot listening on http://0.0.0.0:8787
```

*(Optional)* Environment flags:
```bash
# Run Chromium headless (without showing the browser window)
HEADLESS=true node bot.js

# Custom port or audio device substring
PORT=8787 AUDIO_DEVICE="BlackHole" node bot.js
```

### Stop the Active Meeting Session (Keep Server Running)
- Tap **End & Summarize** inside `VinxaApp`, **or** run:
```bash
curl -X POST http://localhost:8787/leave
```

### Stop Everything & Close Python `.venv` (Clean Shutdown)
1. **Stop the bot server** in the terminal where `node bot.js` is running:
   - Press **`Ctrl + C`**
2. **Make sure no background bot/transcriber/Chrome processes are left running:**
   ```bash
   lsof -ti :8787 | xargs kill -9 2>/dev/null || true
   pkill -f "transcriber.py" 2>/dev/null || true
   ```
3. **Exit (deactivate) the Python `.venv`:**
   ```bash
   deactivate
   ```

### Quick Restart Anytime Later
When you want to run the bot again later (you do **not** need to re-install anything):
```bash
cd "/Volumes/Ansh SSD/Vinxa-ios/teams-bot"
ipconfig getifaddr en0   # Check your Mac's current Wi-Fi IP
node bot.js              # Automatically uses .venv/bin/python3
```
*(You don't even need `source .venv/bin/activate` before `node bot.js`—`bot.js` automatically finds `.venv/bin/python3`.)*

---

## 5. Using It from `VinxaApp` (iPhone)

1. Open **VinxaApp** → tap the **Teams Bot** button (`person.wave.2` / Teams Bot page).
2. Enter your Mac's URL (`http://<mac-ip>:8787`) and tap **Test** → should show **Connected**.
3. Paste a **Microsoft Teams or Google Meet link** (`https://meet.google.com/...`) and tap **Send Bot to Meeting**.
4. Admit `"Vinxa AI NoteTaker"` from the lobby (if lobby / Ask to join is enabled).
   - The recording timer (`00:00`) starts automatically as soon as the bot enters the call (`in_call`), with camera and mic **OFF**.
   - **Google Meet Note:** Google Meet works with the exact same BlackHole + `node bot.js` setup. If you sign into a Google account once in the bot's Chrome window, your session is persisted in `teams-bot/.chrome-profile` across restarts.
5. Tap **End & Summarize** when finished to leave the call and save the AI summary + transcript as a `Session` in `VinxaApp`.

---

## 6. Useful Endpoints & Health Check

- **Health & State:**
  ```bash
  curl http://localhost:8787/health
  ```
- **Manually Join via CLI:**
  ```bash
  curl -X POST http://localhost:8787/join \
    -H "Content-Type: application/json" \
    -d '{"url":"<TEAMS_MEETING_URL>","botName":"Vinxa AI NoteTaker"}'
  ```

---

## 7. Troubleshooting

| Issue | Fix |
| :--- | :--- |
| **Teams asks to verify email / sign in** | Complete the sign-in or email code **once** in the visible Chrome window. Cookies are saved in `teams-bot/.chrome-profile` for future meetings. |
| **Reset saved Teams cookies/login** | Stop the server (`Ctrl + C`) and delete the profile folder: `rm -rf teams-bot/.chrome-profile` |
| **No transcription appearing** | Verify macOS Sound Output is **BlackHole 2ch** (or Multi-Output Device with BlackHole checked) and that the Teams meeting isn't muted on the speaker side. |
| **Echo / audio looping** | Don't play both your Mac Teams app and the bot's Chrome window through Mac speakers at the same time—set Mac Output to **BlackHole 2ch** only and join from your phone/another device. |
| **iPhone can't connect (`Offline`)** | Confirm both devices are on the same Wi-Fi (or iPhone Hotspot) and re-check `ipconfig getifaddr en0`. |


node bot.js

deactivate

MASTER START -->
cd "/Volumes/Ansh SSD/Vinxa-ios/teams-bot"
ipconfig getifaddr en0
node bot.js