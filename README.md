# Vinxa — iOS AI Meeting Assistant

**Vinxa** is a native iOS 17+ SwiftUI application for real-time meeting recording, speaker-diarized transcription, and structured AI summarization—supporting both **100% on-device private AI** (WhisperKit + MLX Llama 3.2 1B) and **live cloud streaming** (Deepgram + Gemini/Groq).

---

## Features Implemented

### 1. Live & Background Audio Recording
- **Background Recording (`UIBackgroundModes: audio`):** Continues capturing microphone audio seamlessly when the screen locks or the app is backgrounded.
- **Interruption & Route-Change Resilience:** Handles phone calls, Siri interruptions (`.began` / `.ended` with `.shouldResume`), and AirPods/headset route changes (`AVAudioSession.routeChangeNotification`) by cleanly tearing down and restarting `AVAudioEngine` without losing captured transcript lines.
- **Live Audio Waveform UI:** 60 FPS `TimelineView` + `Canvas` fluid ribbon waveform in the active recording screen ([FluidWaveformView.swift](VinxaApp/Views/FluidWaveformView.swift)).

### 2. Live Activity & Dynamic Island (`VinxaRecordingWidgetExtension`)
- **Compact Dynamic Island:** Displays a glowing recording dot + live ticking timer (`Text(startDate, style: .timer)`) on the leading side and a 6-bar audio-responsive waveform on the trailing side.
- **Expanded Dynamic Island & Lock Screen Banner:** Displays `"Vinxa Recording"`, live transcript snippet (`liveText` / `lines.last`), real-time mic RMS waveform bars, and the live timer.
- **Lifecycle Safety:** Starts on `RecordingService.start()`, throttles `activity.update` to `0.40s` to keep waveform/snippets responsive, ends immediately on `stop()`, and cleans up stale activities on launch.

### 3. 100% On-Device AI Pipeline (Jetsam / OOM-Safe)
- **Sequential Memory Lifecycle ([MeetingProcessingPipeline.swift](VinxaApp/Services/MeetingProcessingPipeline.swift)):**
  1. **Load WhisperKit** → transcribe `.m4a`/`.wav` audio with word-level timestamps & speaker turn attribution ([LocalTranscriptionService.swift](VinxaApp/Services/LocalTranscriptionService.swift)).
  2. **Unload WhisperKit** (`unloadModels()`) and drain CoreML buffers before loading the LLM.
  3. **Load 4-bit Llama 3.2 1B via MLX Swift** → generate structured Markdown (`### Overview`, `### Key Decisions`, `### Action Items`) and parse into `MeetingSummaryResult` ([LocalSummarizationService.swift](VinxaApp/Services/LocalSummarizationService.swift)).
  4. **Unload SLM & Clear GPU Cache** (`MLX.GPU.clearCache()`).
- **On-Demand Model Downloader ([ModelDownloadManager.swift](VinxaApp/Services/ModelDownloadManager.swift)):**
  - Downloads models on-demand from Hugging Face via `URLSessionDownloadDelegate` into `Application Support/VinxaModels/` (excluded from iCloud backup) with live progress tracking.
  - Supports individual download, cancellation, disk-size reporting, and deletion.

### 4. Configurable AI & Model Settings ([SettingsView.swift](VinxaApp/Views/SettingsView.swift))
- **Transcription Engine:** Switch between **On-Device (WhisperKit)** and **Live Cloud (Deepgram)**.
- **Summarization Engine:** Switch between **On-Device AI (MLX Llama)**, **Cloud AI (Gemini / Groq)**, and **Fast Offline (Apple NLP)** ([AppSettings.swift](VinxaApp/Utils/AppSettings.swift)).
- **Model Variants:**
  - Whisper: `openai_whisper-tiny.en` (~75 MB), `openai_whisper-base.en` (~150 MB), `openai_whisper-small.en` (~480 MB).
  - Local LLM: `mlx-community/Llama-3.2-1B-Instruct-4bit` (~700 MB), `mlx-community/Qwen2.5-1.5B-Instruct-4bit` (~950 MB).

### 5. Local Persistence & PDF Export
- **SwiftData (`@Model`):** Persists `Session` objects (`title`, `createdAt`, `duration`, `linesData`, `summaryText`, `decisionsJSON`, `actionItemsJSON`) in [Session.swift](VinxaApp/Models/Session.swift).
- **PDF Export:** Generates formatted US Letter PDFs with summary, key decisions, action items, and diarized transcript using `UIGraphicsPDFRenderer` ([PDFExportService.swift](VinxaApp/Services/PDFExportService.swift)).

---

## Tech Stack

| Layer | Technology |
| --- | --- |
| **UI & State** | SwiftUI, `@Observable` (Observation framework), `Canvas` + `TimelineView` |
| **Persistence** | SwiftData (`@Model`, `ModelContainer`), `UserDefaults` (`AppSettings`) |
| **Audio Engine** | `AVFoundation` (`AVAudioEngine`, `AVAudioSession`, `AVAudioConverter`) |
| **On-Device STT** | [WhisperKit](https://github.com/argmaxinc/WhisperKit) (`CoreML` / Apple Neural Engine) |
| **On-Device LLM** | [MLX Swift](https://github.com/ml-explore/mlx-swift) & [MLX Swift Examples](https://github.com/ml-explore/mlx-swift-examples) (`MLX`, `MLXLLM`, `MLXLMCommon`) |
| **Live Cloud STT** | Deepgram `nova-2` WebSocket API (`URLSessionWebSocketTask`, diarization enabled) |
| **Cloud / Fallback NLP** | Groq (`llama-3.3-70b-versatile`), Google Gemini, Apple `NaturalLanguage` |
| **Live Activity** | `ActivityKit` & `WidgetKit` (`VinxaRecordingWidgetExtension`) |
| **Export & Feedback** | `UIGraphicsPDFRenderer`, `UIImpactFeedbackGenerator` |

---

## Project Structure

```text
VinxaApp/
├── VinxaApp.xcodeproj/
│   └── project.xcproj
├── VinxaApp/
│   ├── VinxaAppApp.swift                  # App entry point & SwiftData container
│   ├── Info.plist                         # UIBackgroundModes (audio), NSSupportsLiveActivities
│   ├── sample_meeting.wav                 # Sample audio for #if DEBUG pipeline testing
│   ├── Models/
│   │   ├── Session.swift                  # SwiftData session model
│   │   ├── TranscriptLine.swift           # Timestamped diarized line
│   │   ├── OnDeviceMeetingModels.swift    # TranscribedSegment, MeetingSummaryResult, ActionItem
│   │   └── RecordingActivityAttributes.swift
│   ├── Services/
│   │   ├── RecordingService.swift         # AVAudioEngine, background audio, Live Activity lifecycle
│   │   ├── DeepgramService.swift          # Real-time WebSocket transcription
│   │   ├── GeminiService.swift            # Groq / Gemini / Apple NLP summarization
│   │   ├── ModelDownloadManager.swift     # On-demand Hugging Face model downloader
│   │   ├── LocalTranscriptionService.swift# WhisperKit transcription + memory unload
│   │   ├── LocalSummarizationService.swift# MLX Llama 3.2 1B inference + GPU cache clear
│   │   ├── MeetingProcessingPipeline.swift# Sequential Jetsam-safe orchestrator
│   │   ├── PDFExportService.swift         # US Letter PDF generator
│   │   └── Haptics.swift                  # Tactile feedback helpers
│   ├── Utils/
│   │   ├── AppSettings.swift              # Persisted engine & model selections
│   │   ├── VinxaTheme.swift               # Color tokens & gradients
│   │   ├── TimeFormat.swift               # MM:SS formatting
│   │   ├── APIKeys.swift.example          # Template for optional Deepgram/Gemini/Groq keys
│   │   └── APIKeys.swift                  # Gitignored API keys
│   └── Views/
│       ├── HomeView.swift                 # Session feed, search, Settings, #if DEBUG sample test
│       ├── RecordingView.swift            # Live recording screen & waveform
│       ├── NotesView.swift                # Summary, decisions, action items, transcript, PDF share
│       ├── SettingsView.swift             # Engine & model management UI
│       ├── ModelSetupView.swift           # First-time on-device model onboarding
│       ├── ProcessingPipelineView.swift   # Sequential stage progress card
│       ├── FluidWaveformView.swift        # 60 FPS Canvas audio ribbon
│       └── VinxaLogoView.swift            # Brand mark
└── VinxaRecordingWidget/
    ├── Info.plist                         # WidgetKit extension point
    ├── RecordingActivityAttributes.swift  # Shared ActivityAttributes
    ├── VinxaRecordingWidgetBundle.swift   # WidgetBundle entry point
    └── VinxaRecordingLiveActivity.swift   # Dynamic Island & Lock Screen banner UI
```

---

## Setup & Running

1. **Requirements:** Xcode with iOS 17.6+ SDK and a **physical iPhone** (required for MLX Metal GPU kernels, microphone capture, and Dynamic Island / Live Activities).
2. **Optional Cloud API Keys:**
   ```bash
   cp VinxaApp/Utils/APIKeys.swift.example VinxaApp/Utils/APIKeys.swift
   ```
   Add keys for Deepgram, Gemini, or Groq if using Cloud modes (`APIKeys.swift` is gitignored).
3. **Open in Xcode:**
   Open `VinxaApp/VinxaApp.xcodeproj`, select your Development Team under **Signing & Capabilities** for both `VinxaApp` and `VinxaRecordingWidgetExtension`, and ensure `VinxaRecordingWidgetExtension.appex` is embedded in `VinxaApp` (**General → Frameworks, Libraries, and Embedded Content**).
4. **Testing Without Speaking (`#if DEBUG`):**
   Run in Debug mode (`⌘R`) and tap **Test Sample Audio** on the Home screen to run the bundled `sample_meeting.wav` through the full on-device pipeline.
