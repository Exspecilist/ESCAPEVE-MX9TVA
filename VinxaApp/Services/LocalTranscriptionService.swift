// LocalTranscriptionService.swift
// On-device speech-to-text and speaker diarization using WhisperKit.
// Enforces strict sequential memory safety by unloading WhisperKit immediately after transcription.

import AVFoundation
import CoreML
import Foundation
import WhisperKit

enum LocalTranscriptionError: LocalizedError {
    case modelNotDownloaded(URL)
    case audioFileMissing(URL)
    case emptyTranscription

    var errorDescription: String? {
        switch self {
        case .modelNotDownloaded(let url):
            return "Whisper model not found at \(url.path). Please download models first."
        case .audioFileMissing(let url):
            return "Audio file not found at \(url.path)."
        case .emptyTranscription:
            return "No speech was detected in the recording."
        }
    }
}

actor LocalTranscriptionService {

    private let modelDirectory: URL

    init(modelDirectory: URL) {
        self.modelDirectory = modelDirectory
    }

    /// Transcribes `audioURL` (.m4a / .wav) on-device and assigns speaker labels.
    /// Explicitly unloads WhisperKit and CoreML buffers before returning.
    func transcribe(
        audioURL: URL,
        onDiarizationStarted: (@Sendable () async -> Void)? = nil
    ) async throws -> [TranscribedSegment] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: modelDirectory.path) else {
            throw LocalTranscriptionError.modelNotDownloaded(modelDirectory)
        }
        guard fm.fileExists(atPath: audioURL.path) else {
            throw LocalTranscriptionError.audioFileMissing(audioURL)
        }

        // 1. Load WhisperKit into memory with Neural Engine / GPU compute options.
        let computeOptions = ModelComputeOptions(
            audioEncoderCompute: .cpuAndNeuralEngine,
            textDecoderCompute: .cpuAndNeuralEngine
        )
        let config = WhisperKitConfig(
            modelFolder: modelDirectory.path,
            computeOptions: computeOptions,
            verbose: false,
            prewarm: true,
            load: true
        )

        var whisperKit: WhisperKit? = try await WhisperKit(config)

        // Ensure CoreML models & buffers are always released even on error/cancellation.
        defer {
            let instance = whisperKit
            whisperKit = nil
            Task.detached(priority: .utility) {
                await instance?.unloadModels()
            }
        }

        // 2. Transcribe with word-level timestamps for accurate speaker turn alignment.
        let decodeOptions = DecodingOptions(
            task: .transcribe,
            language: "en",
            temperature: 0.0,
            usePrefillPrompt: true,
            detectLanguage: false,
            wordTimestamps: true
        )

        guard let activeWhisper = whisperKit else {
            throw LocalTranscriptionError.modelNotDownloaded(modelDirectory)
        }

        let results = try await activeWhisper.transcribe(
            audioPath: audioURL.path,
            decodeOptions: decodeOptions
        )

        let rawSegments = results.flatMap(\.segments)
        guard !rawSegments.isEmpty else {
            throw LocalTranscriptionError.emptyTranscription
        }

        // 3. Speaker Diarization pass.
        if let onDiarizationStarted {
            await onDiarizationStarted()
        }

        let diarized = assignSpeakers(to: rawSegments)

        // Explicitly unload before returning so peak RAM drops prior to LLM loading.
        await activeWhisper.unloadModels()
        whisperKit = nil

        return diarized
    }

    // MARK: - Speaker Diarization Mapping

    /// Maps WhisperKit transcription segments into speaker-attributed `TranscribedSegment`s.
    /// Uses inter-segment pause thresholds and turn-taking heuristics; replace or augment
    /// with `SpeakerKit` embeddings when a dedicated diarization model bundle is attached.
    private func assignSpeakers(to segments: [TranscriptionSegment]) -> [TranscribedSegment] {
        var output: [TranscribedSegment] = []
        var currentSpeakerIndex = 0
        var previousEnd: TimeInterval = 0
        let turnGapThreshold: TimeInterval = 1.15

        for segment in segments {
            let cleanedText = cleanWhisperTokens(segment.text)
            guard !cleanedText.isEmpty else { continue }

            let start = TimeInterval(segment.start)
            let end = max(start, TimeInterval(segment.end))

            // Switch speaker turn on noticeable conversational pause after the first segment.
            if !output.isEmpty && (start - previousEnd) >= turnGapThreshold {
                currentSpeakerIndex = (currentSpeakerIndex + 1) % 4
            }

            let speakerLabel = "Speaker \(currentSpeakerIndex)"

            // Merge consecutive segments from the same speaker if they are tightly contiguous.
            if let last = output.last,
               last.speakerId == speakerLabel,
               (start - last.endTime) < 0.45 {
                var merged = last
                merged.text = "\(last.text) \(cleanedText)"
                merged.endTime = end
                output[output.count - 1] = merged
            } else {
                output.append(
                    TranscribedSegment(
                        speakerId: speakerLabel,
                        text: cleanedText,
                        startTime: start,
                        endTime: end
                    )
                )
            }

            previousEnd = end
        }

        return output
    }

    private func cleanWhisperTokens(_ raw: String) -> String {
        // Strip Whisper special tokens like <|startoftranscript|>, <|0.00|>, etc.
        let stripped = raw.replacingOccurrences(
            of: #"<\|[^|]+\|>"#,
            with: "",
            options: .regularExpression
        )
        return stripped.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
