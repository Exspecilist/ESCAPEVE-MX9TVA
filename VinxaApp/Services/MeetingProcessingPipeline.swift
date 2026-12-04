// MeetingProcessingPipeline.swift
// Sequential orchestrator for 100% on-device transcription, diarization, and summarization.
// Guarantees WhisperKit is fully deallocated before Llama 3.2 1B is loaded to prevent iOS Jetsam OOM.

import Foundation
import Observation
import SwiftData

enum PipelineStage: Equatable, Sendable {
    case idle
    case transcribing
    case diarizing
    case summarizing
    case completed
    case failed(String)

    var title: String {
        switch self {
        case .idle:         return "Ready"
        case .transcribing: return "Transcribing Audio"
        case .diarizing:    return "Identifying Speakers"
        case .summarizing:  return "Generating AI Summary"
        case .completed:    return "Completed"
        case .failed:       return "Processing Failed"
        }
    }

    var subtitle: String {
        switch self {
        case .idle:         return "Waiting to start"
        case .transcribing: return "Running WhisperKit on Neural Engine..."
        case .diarizing:    return "Attributing speaker turns..."
        case .summarizing:  return "Running Llama 3.2 1B on-device..."
        case .completed:    return "Transcript & summary saved"
        case .failed(let msg): return msg
        }
    }

    var stepIndex: Int {
        switch self {
        case .idle:         return 0
        case .transcribing: return 1
        case .diarizing:    return 2
        case .summarizing:  return 3
        case .completed:    return 4
        case .failed:       return 0
        }
    }
}

enum PipelineError: LocalizedError {
    case modelsNotReady

    var errorDescription: String? {
        switch self {
        case .modelsNotReady:
            return "On-device AI models are not downloaded yet. Please complete model setup first."
        }
    }
}

@MainActor
@Observable
final class MeetingProcessingPipeline {

    // MARK: - Observable UI State

    private(set) var stage: PipelineStage = .idle
    private(set) var isProcessing = false

    private let downloadManager: ModelDownloadManager

    init(downloadManager: ModelDownloadManager) {
        self.downloadManager = downloadManager
    }

    // MARK: - Sequential Pipeline

    /// Processes a recorded audio file (.m4a / .wav) 100% on-device.
    /// Strict sequential lifecycle:
    /// 1. Load WhisperKit -> Transcribe -> Diarize -> Unload WhisperKit
    /// 2. Load Llama 3.2 1B (MLX) -> Summarize -> Unload Llama & Clear GPU Cache
    func processRecording(
        audioURL: URL
    ) async throws -> (segments: [TranscribedSegment], summary: MeetingSummaryResult) {
        downloadManager.checkModelStatus()
        guard downloadManager.areAllModelsReady else {
            stage = .failed(PipelineError.modelsNotReady.localizedDescription)
            throw PipelineError.modelsNotReady
        }

        isProcessing = true
        defer { isProcessing = false }

        do {
            // ── Stage 1: WhisperKit Transcription & Diarization ─────────────────
            stage = .transcribing
            let transcriptionService = LocalTranscriptionService(
                modelDirectory: downloadManager.whisperModelDirectory
            )

            let segments = try await transcriptionService.transcribe(audioURL: audioURL) {
                await MainActor.run {
                    self.stage = .diarizing
                }
            }

            // Allow CoreML / ARC autorelease pools to drain before allocating MLX Metal buffers.
            await Task.yield()

            // ── Stage 2: MLX Llama 3.2 1B Summarization ─────────────────────────
            stage = .summarizing
            let summarizationService = LocalSummarizationService(
                modelDirectory: downloadManager.llmModelDirectory
            )
            let summary = try await summarizationService.generateSummary(segments: segments)

            stage = .completed
            return (segments: segments, summary: summary)
        } catch {
            stage = .failed(error.localizedDescription)
            throw error
        }
    }

    /// Convenience helper that runs the pipeline and persists results into SwiftData.
    @discardableResult
    func processAndSave(
        audioURL: URL,
        into session: Session,
        modelContext: ModelContext
    ) async throws -> (segments: [TranscribedSegment], summary: MeetingSummaryResult) {
        let result = try await processRecording(audioURL: audioURL)
        session.applyOnDeviceResults(segments: result.segments, summary: result.summary)
        try modelContext.save()
        return result
    }

    func reset() {
        stage = .idle
    }
}
