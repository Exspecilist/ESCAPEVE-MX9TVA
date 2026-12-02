// AppSettings.swift
// Persisted user preferences for transcription engine, summarization engine, and on-device models.

import Foundation
import Observation

enum TranscriptionEngine: String, CaseIterable, Identifiable {
    case onDevice = "onDevice"
    case liveCloud = "liveCloud"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .onDevice:  return "On-Device (WhisperKit)"
        case .liveCloud: return "Live Cloud (Deepgram)"
        }
    }

    var subtitle: String {
        switch self {
        case .onDevice:  return "100% private & offline transcription + diarization"
        case .liveCloud: return "Real-time streaming captions via Deepgram WebSocket"
        }
    }
}

enum SummarizationEngine: String, CaseIterable, Identifiable {
    case onDeviceLLM = "onDeviceLLM"
    case cloudGemini = "cloudGemini"
    case appleNLP = "appleNLP"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .onDeviceLLM: return "On-Device AI (MLX Llama)"
        case .cloudGemini: return "Cloud AI (Gemini / Groq)"
        case .appleNLP:    return "Fast Offline (Apple NLP)"
        }
    }

    var subtitle: String {
        switch self {
        case .onDeviceLLM: return "Private local LLM with structured decisions & action items"
        case .cloudGemini: return "Uses configured Gemini or Groq API key"
        case .appleNLP:    return "Instant zero-download extractive summary"
        }
    }
}

enum WhisperModelOption: String, CaseIterable, Identifiable {
    case tinyEn  = "openai_whisper-tiny.en"
    case baseEn  = "openai_whisper-base.en"
    case smallEn = "openai_whisper-small.en"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .tinyEn:  return "Whisper Tiny (English)"
        case .baseEn:  return "Whisper Base (English)"
        case .smallEn: return "Whisper Small (English)"
        }
    }

    var sizeLabel: String {
        switch self {
        case .tinyEn:  return "~75 MB · Fastest"
        case .baseEn:  return "~150 MB · Balanced"
        case .smallEn: return "~480 MB · High Accuracy"
        }
    }
}

enum LLMModelOption: String, CaseIterable, Identifiable {
    case llama32_1B = "mlx-community/Llama-3.2-1B-Instruct-4bit"
    case qwen25_15B = "mlx-community/Qwen2.5-1.5B-Instruct-4bit"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .llama32_1B: return "Llama 3.2 1B Instruct (4-bit)"
        case .qwen25_15B: return "Qwen 2.5 1.5B Instruct (4-bit)"
        }
    }

    var folderName: String {
        rawValue.components(separatedBy: "/").last ?? rawValue
    }

    var sizeLabel: String {
        switch self {
        case .llama32_1B: return "~700 MB · Recommended"
        case .qwen25_15B: return "~950 MB · Alternative"
        }
    }
}

enum AuthMode: String, Codable, Equatable {
    case none
    case apple
    case google
    case guest
}

nonisolated enum CensorMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case off
    case masked
    case redacted

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off:      return "Off"
        case .masked:   return "Masked (f***)"
        case .redacted: return "Redacted"
        }
    }

    var shortLabel: String {
        switch self {
        case .off:      return "Off"
        case .masked:   return "Masked"
        case .redacted: return "Redacted"
        }
    }
}

enum CaptureMode: String, CaseIterable, Identifiable {
    case personalNote = "personalNote"
    case enterpriseMeeting = "enterpriseMeeting"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .personalNote:      return "Personal Note"
        case .enterpriseMeeting: return "Enterprise Meeting"
        }
    }

    var subtitle: String {
        switch self {
        case .personalNote:      return "Back Tap starts recording immediately with zero friction"
        case .enterpriseMeeting: return "Shows 1-tap Consent Confirmed pill & tags saved sessions"
        }
    }
}

@MainActor
@Observable
final class AppSettings {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    var authMode: AuthMode {
        didSet { defaults.set(authMode.rawValue, forKey: Keys.authMode) }
    }

    var userDisplayName: String? {
        didSet { defaults.set(userDisplayName, forKey: Keys.userDisplayName) }
    }

    var userEmail: String? {
        didSet { defaults.set(userEmail, forKey: Keys.userEmail) }
    }

    var hasAcceptedRecordingConsent: Bool {
        didSet { defaults.set(hasAcceptedRecordingConsent, forKey: Keys.hasAcceptedRecordingConsent) }
    }

    var alwaysAskBeforeRecording: Bool {
        didSet { defaults.set(alwaysAskBeforeRecording, forKey: Keys.alwaysAskBeforeRecording) }
    }

    var captureMode: CaptureMode {
        didSet { defaults.set(captureMode.rawValue, forKey: Keys.captureMode) }
    }

    var censorMode: CensorMode {
        didSet { defaults.set(censorMode.rawValue, forKey: Keys.censorMode) }
    }

    var executiveRewriteEnabled: Bool {
        didSet { defaults.set(executiveRewriteEnabled, forKey: Keys.executiveRewriteEnabled) }
    }

    var teamsBotServerURL: String {
        didSet { defaults.set(teamsBotServerURL, forKey: Keys.teamsBotServerURL) }
    }

    var azureSyncBaseURL: String {
        didSet { defaults.set(azureSyncBaseURL, forKey: Keys.azureSyncBaseURL) }
    }

    var azureAccountId: String {
        didSet { defaults.set(azureAccountId, forKey: Keys.azureAccountId) }
    }

    var transcriptionEngine: TranscriptionEngine {
        didSet { defaults.set(transcriptionEngine.rawValue, forKey: Keys.transcriptionEngine) }
    }

    var summarizationEngine: SummarizationEngine {
        didSet { defaults.set(summarizationEngine.rawValue, forKey: Keys.summarizationEngine) }
    }

    var selectedWhisperModel: WhisperModelOption {
        didSet { defaults.set(selectedWhisperModel.rawValue, forKey: Keys.whisperModel) }
    }

    var selectedLLMModel: LLMModelOption {
        didSet { defaults.set(selectedLLMModel.rawValue, forKey: Keys.llmModel) }
    }

    private enum Keys {
        static let authMode = "vinxa.authMode"
        static let userDisplayName = "vinxa.userDisplayName"
        static let userEmail = "vinxa.userEmail"
        static let hasAcceptedRecordingConsent = "vinxa.hasAcceptedRecordingConsent"
        static let alwaysAskBeforeRecording = "vinxa.alwaysAskBeforeRecording"
        static let captureMode = "vinxa.captureMode"
        static let censorMode = "vinxa.censorMode"
        static let executiveRewriteEnabled = "vinxa.executiveRewriteEnabled"
        static let teamsBotServerURL = "vinxa.teamsBotServerURL"
        static let azureSyncBaseURL = "vinxa.azureSyncBaseURL"
        static let azureAccountId = "vinxa.azureAccountId"
        static let transcriptionEngine = "vinxa.transcriptionEngine"
        static let summarizationEngine = "vinxa.summarizationEngine"
        static let whisperModel = "vinxa.selectedWhisperModel"
        static let llmModel = "vinxa.selectedLLMModel"
    }

    private init() {
        let authRaw = defaults.string(forKey: Keys.authMode) ?? ""
        self.authMode = AuthMode(rawValue: authRaw) ?? .none
        self.userDisplayName = defaults.string(forKey: Keys.userDisplayName)
        self.userEmail = defaults.string(forKey: Keys.userEmail)
        self.hasAcceptedRecordingConsent = defaults.bool(forKey: Keys.hasAcceptedRecordingConsent)
        if defaults.object(forKey: Keys.alwaysAskBeforeRecording) == nil {
            self.alwaysAskBeforeRecording = true
        } else {
            self.alwaysAskBeforeRecording = defaults.bool(forKey: Keys.alwaysAskBeforeRecording)
        }

        let cRaw = defaults.string(forKey: Keys.captureMode) ?? ""
        self.captureMode = CaptureMode(rawValue: cRaw) ?? .personalNote

        let censorRaw = defaults.string(forKey: Keys.censorMode) ?? ""
        self.censorMode = CensorMode(rawValue: censorRaw) ?? .masked

        if defaults.object(forKey: Keys.executiveRewriteEnabled) == nil {
            self.executiveRewriteEnabled = true
        } else {
            self.executiveRewriteEnabled = defaults.bool(forKey: Keys.executiveRewriteEnabled)
        }

        let storedBotURL = defaults.string(forKey: Keys.teamsBotServerURL) ?? ""
        self.teamsBotServerURL = storedBotURL.isEmpty ? "http://127.0.0.1:8787" : storedBotURL

        let storedAzureURL = defaults.string(forKey: Keys.azureSyncBaseURL) ?? ""
        self.azureSyncBaseURL = storedAzureURL.isEmpty ? "http://127.0.0.1:7071" : storedAzureURL

        self.azureAccountId = defaults.string(forKey: Keys.azureAccountId) ?? ""

        let tRaw = defaults.string(forKey: Keys.transcriptionEngine) ?? ""
        self.transcriptionEngine = TranscriptionEngine(rawValue: tRaw) ?? .onDevice

        let sRaw = defaults.string(forKey: Keys.summarizationEngine) ?? ""
        self.summarizationEngine = SummarizationEngine(rawValue: sRaw) ?? .onDeviceLLM

        let wRaw = defaults.string(forKey: Keys.whisperModel) ?? ""
        self.selectedWhisperModel = WhisperModelOption(rawValue: wRaw) ?? .baseEn

        let lRaw = defaults.string(forKey: Keys.llmModel) ?? ""
        self.selectedLLMModel = LLMModelOption(rawValue: lRaw) ?? .llama32_1B
    }
}
