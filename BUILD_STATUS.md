# Vinxa — Build Status & Technical Architecture

> **Tagline:** *"The meeting fits in your pocket."*  
> **Privacy Guarantee:** Zero-Knowledge End-to-End Encryption (E2EE) + 100% On-Device AI (WhisperKit & MLX Llama 3.2 1B)

---

## 1. Executive Overview & Current Build Status

**Vinxa** is an offline-first, privacy-centric AI meeting assistant spanning **iOS 17.6+**, a **macOS Companion Meeting Bot**, **Azure Serverless Cloud Sync**, and a **Laptop Web Dashboard**. It captures in-person conversations (including with the screen locked) or joins online Microsoft Teams and Google Meet calls, transcribes and summarizes meetings locally on Apple Silicon, and syncs encrypted notes and audio across devices so neither Microsoft Azure nor any third party can read user data.

### Supported Platforms
- **iPhone / iPad (`VinxaApp`):** Swift 5.9+, SwiftUI, SwiftData, `@Observable`, CoreML (WhisperKit), Metal GPU (MLX Swift), `AVFoundation`, `ActivityKit` / `WidgetKit` (`VinxaRecordingWidgetExtension`), `AppIntents`, `CryptoKit` + `CommonCrypto`.
- **macOS Companion (`teams-bot/`):** Node.js (Express + `ws` + Playwright Chrome) + Python (`faster-whisper` + `sounddevice` + `BlackHole 2ch`).
- **Azure Cloud (`azure-sync/`):** Azure Functions v4 (Node.js), Azure Cosmos DB (NoSQL), Azure Blob Storage (`vinxa-audio`).
- **Web (`web-dashboard/`):** Zero-build static SPA hosted on Azure Static Website / Static Web Apps using browser-native Web Crypto API (`crypto.subtle`).

### Implemented Features & Build Status

| Feature | Status | Key Files |
| :--- | :---: | :--- |
| **On-Device AI Pipeline (WhisperKit + MLX Llama 3.2 1B)** | ✅ Built | `ModelDownloadManager.swift`, `LocalTranscriptionService.swift`, `LocalSummarizationService.swift`, `MeetingProcessingPipeline.swift`, `OnDeviceMeetingModels.swift` |
| **Live Cloud Transcription & Fallback Summarization** | ✅ Built | `DeepgramService.swift`, `GeminiService.swift` |
| **Background Audio + Interruption/Route Recovery** | ✅ Built | `RecordingService.swift`, `Info.plist` (`UIBackgroundModes: audio`) |
| **Dynamic Island & Lock Screen Live Activity** | ✅ Built | `RecordingActivityAttributes.swift`, `VinxaRecordingWidgetBundle.swift`, `VinxaRecordingLiveActivity.swift` |
| **Enterprise Clean Mode & Executive Rewrite** | ✅ Built | `ProfanityFilterService.swift`, `LocalSummarizationService.swift`, `GeminiService.swift`, `PDFExportService.swift`, `NotesView.swift` |
| **Auth Onboarding & Indian DPDP Consent Gate** | ✅ Built | `AuthManager.swift`, `AuthView.swift`, `RecordingConsentSheet.swift`, `AppSettings.swift` |
| **Back Tap / Action Button / Siri Quick-Record** | ✅ Built | `VinxaRecordingIntents.swift` (`QuickRecordingCoordinator`, `VinxaShortcutsProvider`), `HomeView.swift`, `RecordingView.swift` |
| **iOS 18 App Icon (Light, Dark, Tinted)** | ✅ Built | `AppIcon.appiconset/{AppIcon-Light,AppIcon-Dark,AppIcon-Tinted}.png`, `Contents.json` |
| **Teams & Google Meet Listener Bot** | ✅ Built | `teams-bot/{bot.js,transcriber.py,SETUP.md}`, `TeamsBotService.swift`, `TeamsBotView.swift` |
| **Zero-Knowledge E2EE & Azure Cloud Sync** | ✅ Live | `CryptoService.swift`, `AzureSyncService.swift`, `Session.swift`, `azure-sync/src/index.js`, `azure-sync/deploy.sh` |
| **Laptop Companion Web Dashboard** | ✅ Live | `web-dashboard/{index.html,app.js,styles.css,staticwebapp.config.json}` |

---

## 2. System Architecture & Data Flows

### High-Level Architecture

```mermaid
flowchart LR
    subgraph iPhone["iPhone (VinxaApp + VinxaRecordingWidget)"]
        UI["SwiftUI Views\n(Home, Recording, Notes, Settings)"]
        REC["RecordingService\n(AVAudioEngine -> .m4a)"]
        PIPE["MeetingProcessingPipeline\n(WhisperKit -> MLX Llama 3.2 1B)"]
        CENSOR["ProfanityFilterService\n(Off / Masked / Redacted)"]
        CRYPTO["CryptoService\n(Keychain MasterKey + PBKDF2 + AES-GCM)"]
        SYNC["AzureSyncService\n(NWPathMonitor Offline Queue)"]
        SD[("SwiftData\n(Session)")]
    end

    subgraph MacBot["Mac Companion (teams-bot/)"]
        BOT["bot.js\n(Playwright Chrome :8787)"]
        BH["BlackHole 2ch\n(16 kHz Audio)"]
        FW["transcriber.py\n(faster-whisper base.en)"]
        BOT --> BH --> FW
    end

    subgraph Azure["Azure Cloud (Zero-Knowledge)"]
        FUNC["Azure Functions v4\n(azure-sync/src/index.js)"]
        COSMOS[("Cosmos DB\n(Wrapped Key + Encrypted JSON)")]
        BLOB[("Blob Storage\n(Encrypted .enc Audio via SAS)")]
        FUNC --> COSMOS
        FUNC --> BLOB
    end

    subgraph Web["Laptop Web Dashboard (web-dashboard/)"]
        SPA["Static SPA\n(Web Crypto API crypto.subtle)"]
    end

    REC --> SD
    PIPE --> SD
    CENSOR --> UI
    SD --> CRYPTO --> SYNC
    SYNC -->|"HTTPS POST /api/keys, /api/sessions\nDELETE /api/sessions/{id}"| FUNC
    SYNC -->|"Direct PUT .enc via 15m SAS URL"| BLOB
    FW -->|"WebSocket /ws/transcript"| UI
    SPA -->|"GET /api/keys, /api/sessions, /audio-url"| FUNC
    SPA -->|"Direct GET .enc via 15m SAS URL"| BLOB
```

### Zero-Knowledge E2EE Key & Data Flow

```mermaid
sequenceDiagram
    participant Phone as VinxaApp (iOS)
    participant Keychain as iOS Keychain
    participant Azure as Azure Functions + Cosmos/Blob
    participant Browser as Laptop Browser (Web Crypto)

    Phone->>Keychain: Generate & store 256-bit MasterKey
    Phone->>Phone: Derive WrappingKey = PBKDF2(PIN, 16B salt, 100k, SHA-256)
    Phone->>Phone: Wrap MasterKey with AES-GCM(WrappingKey)
    Phone->>Azure: POST /api/keys {accountId, salt, wrappedKey, nonce, tag}
    Note over Azure: Azure stores only wrapped key.\nNever sees PIN or MasterKey.

    Phone->>Phone: Encrypt Session JSON & .m4a with MasterKey (AES-GCM)
    Phone->>Azure: POST /api/sessions {nonce, ciphertext, tag, hasAudio}
    Azure-->>Phone: 200 OK + 15-min Blob SAS Upload URL
    Phone->>Azure: PUT <accountId>/<sessionId>.enc (to Blob Storage)

    Browser->>Azure: GET /api/keys?accountId=...
    Browser->>Browser: Derive WrappingKey = PBKDF2(PIN, salt, 100k, SHA-256)
    Browser->>Browser: Unwrap MasterKey in RAM via crypto.subtle
    Browser->>Azure: GET /api/sessions & GET /api/sessions/{id}/audio-url
    Browser->>Browser: Decrypt JSON & .enc audio in RAM -> HTML5 <audio>
```

---

## 3. Deep-Dive Per Feature

### A. On-Device AI Pipeline & Jetsam / OOM Protection
- **Files:** `ModelDownloadManager.swift`, `LocalTranscriptionService.swift`, `LocalSummarizationService.swift`, `MeetingProcessingPipeline.swift`, `OnDeviceMeetingModels.swift`
- **How It Works:**
  1. **On-Demand Downloads (`ModelDownloadManager`):** Queries Hugging Face Hub's tree API (`/api/models/{repo}/tree/main?recursive=true`) and downloads files via `URLSessionDownloadDelegate` into `Application Support/VinxaModels/` with `isExcludedFromBackup = true`. Supports `Whisper Tiny/Base/Small` and `Llama-3.2-1B-Instruct-4bit` / `Qwen2.5-1.5B-Instruct-4bit`.
  2. **Sequential Pipeline (`MeetingProcessingPipeline.processRecording(audioURL:)`):**
     - **Step 1 (`.transcribing` → `.diarizing`):** `LocalTranscriptionService` (`actor`) loads `WhisperKit` with `ModelComputeOptions(audioEncoderCompute: .cpuAndNeuralEngine, textDecoderCompute: .cpuAndNeuralEngine)`, transcribes with `wordTimestamps: true`, groups speaker turns into `[TranscribedSegment]`, and explicitly calls `await activeWhisper.unloadModels()` + sets `whisperKit = nil` in `defer`.
     - **Memory Breather:** Calls `await Task.yield()` so CoreML ARC/autorelease pools drain.
     - **Step 2 (`.summarizing`):** `LocalSummarizationService` (`actor`) sets `MLX.GPU.set(cacheLimit: 20 * 1024 * 1024)`, loads 4-bit `Llama-3.2-1B-Instruct` via `LLMModelFactory.shared.loadContainer`, generates structured Markdown (`### Overview`, `### Key Decisions`, `### Action Items`), parses into `MeetingSummaryResult`, and in `defer` sets `modelContainer = nil` and calls `MLX.GPU.clearCache()`.
- **Why This Decision Was Made:**
  - Base iPhones have strict ~2–2.5 GB app memory limits (Jetsam). Loading WhisperKit CoreML weights and MLX 4-bit LLM weights simultaneously would cause OS termination. Sequential load/unload guarantees peak RAM stays safe.
  - Downloading models to `Application Support` (excluded from iCloud backup) keeps the App Store `.ipa` lightweight instead of bundling ~850 MB+ of weights.

---

### B. Audio Capture, Background Recording & Live Activity
- **Files:** `RecordingService.swift`, `Info.plist`, `RecordingActivityAttributes.swift`, `VinxaRecordingLiveActivity.swift`, `VinxaRecordingWidgetBundle.swift`
- **How It Works:**
  1. `Info.plist` enables `UIBackgroundModes: ["audio"]` and `NSSupportsLiveActivities: true`.
  2. `RecordingService.configureAudioSession()` configures `AVAudioSession.sharedInstance()` on a background queue with `.playAndRecord`, mode `.spokenAudio`, and options `[.defaultToSpeaker, .allowBluetoothHFP, .mixWithOthers]`.
  3. `createAndStartEngine()` creates a fresh `AVAudioEngine`, opens an `AVAudioFile` at `Documents/Recordings/<uuid>.m4a` (AAC), and installs a bus-0 tap that simultaneously writes `.m4a` frames, streams 16 kHz PCM to `DeepgramService`, and computes normalized mic RMS (`computeNormalizedRMS(from:)`).
  4. **Interruption & Route Recovery:** Observing `AVAudioSession.interruptionNotification` freezes `elapsed` into `accumulatedBeforeInterruption` on `.began`, tears down the engine without losing `lines`, and restarts on `.ended` (`.shouldResume`). Observing `routeChangeNotification` restarts the engine tap when AirPods connect/disconnect.
  5. **Dynamic Island & Lock Screen:** `startLiveActivity()` requests `Activity<RecordingActivityAttributes>`. Both the compact Dynamic Island and Lock Screen banner use `Text(context.attributes.startDate, style: .timer)` (rendered natively by SpringBoard at 60 FPS even while locked) alongside a 6-bar waveform updated via `activity.update(...)` throttled to `0.40s` to stay within ActivityKit's background budget.
- **Why This Decision Was Made:**
  - `.playAndRecord` + `.spokenAudio` + `allowBluetoothHFP` is required so iOS keeps the mic active across screen lock and Bluetooth headsets.
  - Using `Text(startDate, style: .timer)` avoids waking the app every second just to tick a clock, reserving `activity.update` budget for live censored transcript snippets and audio-responsive waveform bars.

---

### C. Zero-Knowledge E2EE & Azure Cloud Sync
- **Files:** `CryptoService.swift`, `AzureSyncService.swift`, `Session.swift`, `azure-sync/src/index.js`, `azure-sync/deploy.sh`
- **How It Works:**
  1. **Cryptographic Primitives (`CryptoService`):**
     - Generates a 256-bit `SymmetricKey` (`MasterKey`) stored in iOS Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`).
     - `wrapMasterKey(pin:)` derives a 256-bit wrapping key via `CommonCrypto` `CCKeyDerivationPBKDF` (`PBKDF2-HMAC-SHA256`, `100_000` iterations, 16-byte random salt) and seals the `MasterKey` with `AES.GCM`.
     - `encryptData(_:)` encrypts session JSON into `{ nonce (12B), ciphertext, tag (16B) }`.
     - `encryptBlob(_:)` seals raw `.m4a` bytes into `[12-byte nonce][ciphertext][16-byte tag]` (`sealedBox.combined`).
  2. **Azure Serverless Endpoints (`azure-sync/src/index.js`):**
     - `GET /api/health` → `{ status: "ok", service: "vinxa-azure-sync" }`
     - `POST/GET /api/keys` → Upserts/reads `{ accountId, salt, wrappedKey, nonce, tag }` in Cosmos DB (`vinxa/sync`, partition key `/accountId`).
     - `POST/GET /api/sessions` → Upserts/lists encrypted session documents and, when `hasAudio: true`, returns a 15-minute Blob SAS upload URL (`vinxa-audio/<accountId>/<sessionId>.enc`, permissions `"cw"`).
     - `GET /api/sessions/{id}/audio-url` → Returns a 15-minute Blob SAS read URL (permissions `"r"`).
     - `DELETE /api/sessions/{id}?accountId=...` → Deletes the Cosmos DB document and calls `deleteIfExists()` on the `.enc` Blob.
  3. **Offline Queue (`AzureSyncService`):** Uses `Network.NWPathMonitor` to detect connectivity changes. Sessions saved offline remain `.pending` in SwiftData and auto-sync when `path.status == .satisfied`.
- **Why This Decision Was Made:**
  - **Cosmos DB + Blob SAS URLs:** Cosmos DB handles fast indexed queries (`ORDER BY c.createdAt DESC`) for small encrypted JSON records, while Azure Blob Storage handles large `.enc` audio files directly from iPhone/browser via short-lived 15-minute SAS URLs—avoiding Azure Functions payload limits and proxy bottlenecks.
  - **Zero-Knowledge:** Because PBKDF2 key wrapping and AES-GCM encryption happen strictly on-device, Azure only ever stores opaque ciphertext.

---

### D. Laptop Companion Web Dashboard
- **Files:** `web-dashboard/{index.html,app.js,styles.css,staticwebapp.config.json}`
- **How It Works:**
  1. Hosted as a zero-build static SPA (deployed to Azure Storage `$web` static website).
  2. On unlock, `unwrapMasterKey(pin, keyBundle)` imports the Sync PIN into `crypto.subtle`, derives the `PBKDF2` (`SHA-256`, `100000` iterations) `AES-GCM` wrapping key, concatenates `wrappedKey || tag`, and decrypts the 32-byte `MasterKey` into browser RAM (`non-extractable` `CryptoKey`).
  3. Fetches `GET /api/sessions`, decrypts each session JSON with `crypto.subtle.decrypt("AES-GCM", ...)`, and renders Summary, Key Decisions, Action Items, and Transcript (applying `censorText(text, mode)` if Clean Mode was active).
  4. When a meeting has `hasAudio`, fetches the 15-minute SAS read URL, downloads the `.enc` `ArrayBuffer`, slices `nonce = bytes.slice(0, 12)` and `cipherAndTag = bytes.slice(12)`, decrypts in memory, and plays it via `URL.createObjectURL(new Blob([decBuf], { type: "audio/mp4" }))` in `<audio controls>`.
- **Why This Decision Was Made:**
  - Using native `crypto.subtle` requires zero third-party crypto libraries, zero build tooling, and guarantees identical AES-GCM / PBKDF2 interoperability with iOS `CryptoKit` + `CommonCrypto`.

---

### E. Enterprise Clean Mode & Compliance
- **Files:** `ProfanityFilterService.swift`, `Session.swift`, `RecordingView.swift`, `RecordingService.swift`, `NotesView.swift`, `PDFExportService.swift`, `LocalSummarizationService.swift`, `GeminiService.swift`, `RecordingConsentSheet.swift`
- **How It Works:**
  1. **Zero-Latency Regex Filter (`ProfanityFilterService`):** Compiles a word-boundary regex (`\b(<roots>)(?:suffixes)?\b`, case-insensitive) supporting `.off`, `.masked` (`f***`), and `.redacted` (`[REDACTED]`) without false-positives on words like `"class"`, `"assistant"`, or `"document"`.
  2. **Per-Session Non-Destructive Persistence:** `Session` stores `censorModeRaw: String?` (captured from `AppSettings.shared.censorMode` at recording time) while keeping raw `lines` intact in SwiftData. Users can switch `Off` / `Masked` / `Redacted` per recording in `NotesView` (`Censor: ...` pill).
  3. **End-to-End Enforcement:** Applied in `RecordingView` live captions, `RecordingService.updateLiveActivityState()` Lock Screen snippets, `NotesView` Summary + Transcript, `Session.exportText(censorMode:)`, and `PDFExportService.export(session:censorMode:)`.
  4. **Tier-2 Executive Rewrite:** When `executiveRewriteEnabled` is `true`, `LocalSummarizationService` and `GeminiService` instruct the LLM to rewrite profanity/heated slang into neutral business English, followed by a `ProfanityFilterService` safety pass.
  5. **Pre-Recording Consent Gate (`RecordingConsentSheet`):** Displays a concise 2-line Indian privacy/DPDP notice and requires checking `"I have informed all & have their consent."` before `RecordingService.start()` executes.

---

### F. Back Tap Quick-Record & Auth Onboarding
- **Files:** `VinxaRecordingIntents.swift`, `AuthManager.swift`, `AuthView.swift`, `VinxaAppApp.swift`, `HomeView.swift`, `SettingsView.swift`
- **How It Works:**
  1. **AppIntents (`VinxaRecordingIntents.swift`):** `StartVinxaRecordingIntent` (`openAppWhenRun = true`) checks `AVAudioApplication.requestRecordPermission()`, fires `Haptics.recordStart()`, and sets `QuickRecordingCoordinator.shared.pendingStart = true`. `HomeView` checks `coordinator.pendingStart` both in `.task` (cold launch) and `.onChange` (warm foreground). `StopVinxaRecordingIntent` (`openAppWhenRun = false`) stops and saves the session. `VinxaShortcutsProvider` registers both in iOS Shortcuts / Back Tap / Action Button / Siri.
  2. **Capture Modes:** `AppSettings.shared.captureMode` supports `.personalNote` (zero-friction Back Tap start) and `.enterpriseMeeting` (displays a 1-tap `Consent Confirmed` pill on `RecordingView` and prefixes saved titles with `[Enterprise]`).
  3. **Auth Onboarding (`AuthManager` + `AuthView`):** `VinxaAppApp` gates on `settings.authMode == .none`, offering **Continue with Apple** (`ASAuthorizationAppleIDCredential`), **Continue with Google** (`ASWebAuthenticationSession` with local fallback if OAuth client ID is unset), or **Continue as Guest**.

---

### G. Microsoft Teams & Google Meet Bot
- **Files:** `teams-bot/{bot.js,transcriber.py,package.json,requirements.txt,SETUP.md}`, `TeamsBotService.swift`, `TeamsBotView.swift`
- **How It Works:**
  1. `TeamsBotView` sends `POST /join { url, botName }` to `bot.js` (`0.0.0.0:8787`) and connects to `ws://<mac-ip>:8787/ws/transcript`.
  2. `bot.js` launches persistent Chrome (`.chrome-profile`, `ignoreDefaultArgs: ["--enable-automation"]`, `--disable-blink-features=AutomationControlled`), routes `meet.google.com` to `joinGoogleMeet` or Teams links to `joinTeamsFlow`, disables mic & camera (`ensureMediaOff`), waits in `lobby`, and polls for the in-call Leave button.
  3. Once `in_call`, `bot.js` spawns `transcriber.py`, which captures 16 kHz mono audio from `BlackHole 2ch`, skips silence via RMS VAD (`RMS_THRESHOLD = 0.0015`), runs `faster-whisper` (`base.en`, `int8`) in 4-second chunks, and streams JSON transcript lines over WebSocket to `TeamsBotService`.
  4. **Cloud Option:** `teams-bot/` can be containerized (Node 22 + Playwright Chromium + PulseAudio null-sink + `faster-whisper`) and deployed to **Azure Container Apps** for zero Mac dependency.

---

## 4. Judge Q&A Cheat Sheet

1. **How do you prove Azure cannot read user meetings or audio?**
   > `CryptoService` generates a 256-bit `MasterKey` in the iOS Keychain and wraps it locally using `PBKDF2-HMAC-SHA256` (100,000 iterations) before calling `POST /api/keys`. All session JSON and `.m4a` audio bytes are sealed with `AES-GCM` on-device before leaving the iPhone, so Cosmos DB and Blob Storage only ever store ciphertexts, nonces, and tags.

2. **Why run WhisperKit and Llama 3.2 1B sequentially instead of in parallel?**
   > Base iPhones enforce a strict ~2–2.5 GB app memory cap (Jetsam). In `MeetingProcessingPipeline`, `LocalTranscriptionService` explicitly calls `unloadModels()` and releases `WhisperKit` before `LocalSummarizationService` loads 4-bit Llama 3.2 1B via MLX and caps `MLX.GPU.set(cacheLimit: 20 MB)`—preventing out-of-memory crashes.

3. **Why use Azure Blob SAS URLs instead of uploading audio through Azure Functions?**
   > Proxying multi-megabyte `.enc` audio files through an Azure Function hits serverless payload limits and doubles bandwidth latency. Returning a short-lived 15-minute Blob SAS URL lets the iPhone `PUT` and the browser `GET` encrypted audio directly against Azure Blob Storage.

4. **How do you handle offline recording, syncing, and deletes?**
   > `Session` persists locally in SwiftData with `syncStatus` (`pending`, `syncing`, `synced`, `failed`), and `RecordingService` writes `.m4a` audio to `Documents/Recordings/`. `AzureSyncService` monitors connectivity with `NWPathMonitor` and auto-syncs pending sessions when online; deleting a session on iPhone removes the local `.m4a` and calls `DELETE /api/sessions/{id}` to delete both the Cosmos DB document and the `.enc` Blob.

5. **How does the Dynamic Island timer stay accurate when the screen is locked?**
   > `VinxaRecordingLiveActivity` uses `Text(context.attributes.startDate, style: .timer)`, which SpringBoard renders natively without waking the app. Meanwhile, `RecordingService` keeps `AVAudioEngine` alive via `UIBackgroundModes: audio` and throttles `activity.update(...)` to `0.40s` for censored transcript snippets and 6-bar RMS waveform levels.

6. **Does Clean Mode destroy the original transcript if someone wants to review it later?**
   > No. `Session` stores raw `lines` in SwiftData alongside a lightweight-migration-safe `censorModeRaw` (`off`, `masked`, `redacted`). `ProfanityFilterService` filters at display and export time (`RecordingView`, `NotesView`, `PDFExportService`, `web-dashboard/app.js`), so users can toggle between Clean and Original per session.

7. **How do you avoid false positives like censoring "class" or "assistant"?**
   > `ProfanityFilterService` compiles a word-boundary regex (`\b...\b`) with explicit morphological suffixes rather than naive substring matching, ensuring benign words like `"class"`, `"assistant"`, and `"document"` are never altered.

8. **Why build a Playwright + BlackHole bot for Teams and Google Meet instead of using a paid meeting-bot API?**
   > Paid meeting-bot SaaS APIs charge per-minute fees and send meeting audio to third-party servers. Our `teams-bot/` companion runs locally on macOS (or in a Docker container on Azure Container Apps) using Playwright Chrome, `BlackHole 2ch`, and `faster-whisper` at zero per-minute cost.
