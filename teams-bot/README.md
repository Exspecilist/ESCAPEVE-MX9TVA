# Vinxa Teams Bot (Mac Companion Server)

Local Node.js + Playwright + `faster-whisper` companion service that joins Microsoft Teams meetings on your Mac and streams live transcripts to **Vinxa** on your iPhone over local Wi-Fi.

## 1. Install Virtual Audio Driver (BlackHole 2ch)
1. Install BlackHole 2ch:
   ```bash
   brew install blackhole-2ch
   ```
2. Open **Audio MIDI Setup** on your Mac → click **`+`** → **Create Multi-Output Device**.
3. Check both your **Mac Speakers / Headphones** and **BlackHole 2ch**, and set this Multi-Output Device as your Mac's **System Output** so you can still hear the meeting while `transcriber.py` captures it.

## 2. Install Node.js & Python Dependencies
```bash
cd "/Volumes/Ansh SSD/Vinxa-ios/teams-bot"

# Node.js + Playwright Chromium
npm install
npx playwright install chromium

# Python faster-whisper transcriber
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

## 3. Start the Companion Server
```bash
npm start
```
The server listens on **`http://0.0.0.0:8787`** (`GET /health`, `POST /join`, `POST /leave`, and WebSocket `ws://<mac-ip>:8787/ws/transcript`).

## 4. Connect from Vinxa iOS
1. Find your Mac's local IP (e.g., `ipconfig getifaddr en0`).
2. Open **Vinxa → Teams Bot** on your iPhone.
3. Enter `http://<your-mac-ip>:8787`, tap **Test**, paste a Microsoft Teams meeting link, and tap **Send Bot to Meeting**.
