// ModelDownloadManager.swift
// On-demand model downloader for WhisperKit and MLX Llama 3.2 1B-Instruct (4-bit).
// Stores models in Application Support (excluded from iCloud backup) to keep the app bundle small.

import Foundation
import Observation

// MARK: - Download Status

enum ModelDownloadStatus: Equatable, Sendable {
    case notDownloaded
    case downloading(Double) // 0.0 ... 1.0
    case ready
    case error(String)

    var isReady: Bool {
        if case .ready = self { return true }
        return false
    }

    var isDownloading: Bool {
        if case .downloading = self { return true }
        return false
    }
}

enum LocalModelKind: String, CaseIterable, Identifiable {
    case whisper
    case llama

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .whisper: return "Whisper Base (English)"
        case .llama:   return "Llama 3.2 1B Instruct (4-bit)"
        }
    }

    var repoId: String {
        switch self {
        case .whisper: return ModelDownloadManager.defaultWhisperModelId
        case .llama:   return ModelDownloadManager.defaultLLMModelId
        }
    }

    var estimatedSizeLabel: String {
        switch self {
        case .whisper: return "~150 MB"
        case .llama:   return "~700 MB"
        }
    }
}

// MARK: - ModelDownloadManager

@MainActor
@Observable
final class ModelDownloadManager {

    // MARK: - Default Model Identifiers

    static let defaultWhisperModelId = "argmaxinc/whisperkit-coreml"
    static let defaultWhisperVariant = "openai_whisper-base.en"
    static let defaultLLMModelId     = "mlx-community/Llama-3.2-1B-Instruct-4bit"

    // MARK: - Observable State

    var whisperStatus: ModelDownloadStatus = .notDownloaded
    var llmStatus: ModelDownloadStatus = .notDownloaded

    var areAllModelsReady: Bool {
        whisperStatus.isReady && llmStatus.isReady
    }

    var overallProgress: Double {
        let w = progressValue(for: whisperStatus)
        let l = progressValue(for: llmStatus)
        return (w + l) / 2.0
    }

    // MARK: - Storage Locations

    private let fileManager = FileManager.default
    private var downloadTask: Task<Void, Never>?

    var modelsRootDirectory: URL {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("VinxaModels", isDirectory: true)
    }

    var whisperModelDirectory: URL {
        modelsRootDirectory
            .appendingPathComponent("whisper", isDirectory: true)
            .appendingPathComponent(AppSettings.shared.selectedWhisperModel.rawValue, isDirectory: true)
    }

    var llmModelDirectory: URL {
        modelsRootDirectory
            .appendingPathComponent("llm", isDirectory: true)
            .appendingPathComponent(AppSettings.shared.selectedLLMModel.folderName, isDirectory: true)
    }

    init() {
        checkModelStatus()
    }

    // MARK: - Public API

    /// Checks disk state for both WhisperKit and MLX Llama models.
    func checkModelStatus() {
        whisperStatus = isDirectoryPopulated(whisperModelDirectory, markerFile: "config.json")
            ? .ready
            : .notDownloaded

        llmStatus = isDirectoryPopulated(llmModelDirectory, markerFile: "config.json")
            ? .ready
            : .notDownloaded
    }

    /// Downloads any missing models sequentially to avoid peak network/disk pressure.
    func downloadModels() async {
        await runDownload(includeWhisper: !whisperStatus.isReady, includeLLM: !llmStatus.isReady)
    }

    func downloadWhisperOnly() async {
        await runDownload(includeWhisper: true, includeLLM: false)
    }

    func downloadLLMOnly() async {
        await runDownload(includeWhisper: false, includeLLM: true)
    }

    private func runDownload(includeWhisper: Bool, includeLLM: Bool) async {
        guard downloadTask == nil else { return }

        let task = Task { @MainActor in
            defer { self.downloadTask = nil }

            do {
                try ensureModelsRootDirectory()

                if includeWhisper && !whisperStatus.isReady {
                    try await downloadWhisperModel()
                }
                if includeLLM && !llmStatus.isReady {
                    try await downloadLLMModel()
                }
            } catch is CancellationError {
                checkModelStatus()
            } catch {
                let message = error.localizedDescription
                if case .downloading = whisperStatus {
                    whisperStatus = .error(message)
                }
                if case .downloading = llmStatus {
                    llmStatus = .error(message)
                }
            }
        }

        downloadTask = task
        await task.value
    }

    /// Cancels an active download if running.
    func cancelDownloads() {
        downloadTask?.cancel()
        downloadTask = nil
        checkModelStatus()
    }

    /// Deletes the currently selected Whisper model from disk.
    func deleteWhisperModel() throws {
        cancelDownloads()
        if fileManager.fileExists(atPath: whisperModelDirectory.path) {
            try fileManager.removeItem(at: whisperModelDirectory)
        }
        checkModelStatus()
    }

    /// Deletes the currently selected LLM model from disk.
    func deleteLLMModel() throws {
        cancelDownloads()
        if fileManager.fileExists(atPath: llmModelDirectory.path) {
            try fileManager.removeItem(at: llmModelDirectory)
        }
        checkModelStatus()
    }

    /// Deletes all downloaded on-device models to reclaim storage.
    func deleteModels() throws {
        cancelDownloads()
        if fileManager.fileExists(atPath: modelsRootDirectory.path) {
            try fileManager.removeItem(at: modelsRootDirectory)
        }
        whisperStatus = .notDownloaded
        llmStatus = .notDownloaded
    }

    /// Returns formatted disk usage for a downloaded model directory.
    func directorySizeString(for url: URL) -> String? {
        guard fileManager.fileExists(atPath: url.path),
              let enumerator = fileManager.enumerator(
                at: url,
                includingPropertiesForKeys: [.fileSizeKey],
                options: [.skipsHiddenFiles]
              ) else { return nil }

        var totalBytes: Int64 = 0
        for case let fileURL as URL in enumerator {
            if let size = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                totalBytes += Int64(size)
            }
        }
        guard totalBytes > 0 else { return nil }
        return ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)
    }

    // MARK: - Private Download Flows

    private func downloadWhisperModel() async throws {
        let variant = AppSettings.shared.selectedWhisperModel.rawValue
        whisperStatus = .downloading(0.0)

        let files = try await fetchHuggingFaceTree(
            repoId: Self.defaultWhisperModelId,
            subpath: variant
        )

        guard !files.isEmpty else {
            throw ModelDownloadError.emptyManifest(Self.defaultWhisperModelId)
        }

        try await downloadFiles(
            files,
            repoId: Self.defaultWhisperModelId,
            stripPrefix: variant + "/",
            destinationRoot: whisperModelDirectory
        ) { [weak self] progress in
            self?.whisperStatus = .downloading(progress)
        }

        whisperStatus = .ready
    }

    private func downloadLLMModel() async throws {
        let repoId = AppSettings.shared.selectedLLMModel.rawValue
        llmStatus = .downloading(0.0)

        let files = try await fetchHuggingFaceTree(
            repoId: repoId,
            subpath: nil
        )

        guard !files.isEmpty else {
            throw ModelDownloadError.emptyManifest(repoId)
        }

        try await downloadFiles(
            files,
            repoId: repoId,
            stripPrefix: nil,
            destinationRoot: llmModelDirectory
        ) { [weak self] progress in
            self?.llmStatus = .downloading(progress)
        }

        llmStatus = .ready
    }

    // MARK: - Hugging Face Hub Tree & URLSessionDownloadDelegate

    private struct HFEntry: Decodable {
        let type: String
        let path: String
        let size: Int64?
    }

    private func fetchHuggingFaceTree(repoId: String, subpath: String?) async throws -> [HFEntry] {
        var urlString = "https://huggingface.co/api/models/\(repoId)/tree/main"
        if let subpath, !subpath.isEmpty {
            urlString += "/\(subpath)"
        }
        urlString += "?recursive=true"

        guard let url = URL(string: urlString) else {
            throw ModelDownloadError.invalidURL(urlString)
        }

        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw ModelDownloadError.httpError((response as? HTTPURLResponse)?.statusCode ?? -1)
        }

        let entries = try JSONDecoder().decode([HFEntry].self, from: data)
        return entries.filter { $0.type == "file" }
    }

    private func downloadFiles(
        _ entries: [HFEntry],
        repoId: String,
        stripPrefix: String?,
        destinationRoot: URL,
        onProgress: @escaping @MainActor (Double) -> Void
    ) async throws {
        let totalBytes = max(1, entries.reduce(Int64(0)) { $0 + ($1.size ?? 0) })
        var completedBytes: Int64 = 0

        for entry in entries {
            try Task.checkCancellation()

            let relativePath: String
            if let prefix = stripPrefix, entry.path.hasPrefix(prefix) {
                relativePath = String(entry.path.dropFirst(prefix.count))
            } else {
                relativePath = entry.path
            }

            let destinationURL = destinationRoot.appendingPathComponent(relativePath)
            if fileManager.fileExists(atPath: destinationURL.path) {
                completedBytes += entry.size ?? 0
                onProgress(min(1.0, Double(completedBytes) / Double(totalBytes)))
                continue
            }

            try fileManager.createDirectory(
                at: destinationURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )

            let encodedPath = entry.path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? entry.path
            let fileURLString = "https://huggingface.co/\(repoId)/resolve/main/\(encodedPath)"
            guard let sourceURL = URL(string: fileURLString) else {
                throw ModelDownloadError.invalidURL(fileURLString)
            }

            let fileSize = entry.size ?? 0
            let downloader = FileDownloadDelegateSession()
            let tempURL = try await downloader.download(from: sourceURL) { fileProgress in
                let currentTotal = completedBytes + Int64(Double(fileSize) * fileProgress)
                let fraction = min(1.0, Double(currentTotal) / Double(totalBytes))
                Task { @MainActor in
                    onProgress(fraction)
                }
            }

            if fileManager.fileExists(atPath: destinationURL.path) {
                try fileManager.removeItem(at: destinationURL)
            }
            try fileManager.moveItem(at: tempURL, to: destinationURL)

            completedBytes += fileSize
            onProgress(min(1.0, Double(completedBytes) / Double(totalBytes)))
        }
    }

    // MARK: - Helpers

    private func ensureModelsRootDirectory() throws {
        var root = modelsRootDirectory
        if !fileManager.fileExists(atPath: root.path) {
            try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        }
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        try root.setResourceValues(resourceValues)
    }

    private func isDirectoryPopulated(_ directory: URL, markerFile: String) -> Bool {
        let marker = directory.appendingPathComponent(markerFile)
        return fileManager.fileExists(atPath: marker.path)
    }

    private func progressValue(for status: ModelDownloadStatus) -> Double {
        switch status {
        case .notDownloaded, .error: return 0.0
        case .downloading(let p):    return p
        case .ready:                 return 1.0
        }
    }
}

// MARK: - URLSessionDownloadDelegate Wrapper

private final class FileDownloadDelegateSession: NSObject, URLSessionDownloadDelegate {
    private var continuation: CheckedContinuation<URL, Error>?
    private var progressHandler: ((Double) -> Void)?
    private var session: URLSession?

    func download(from url: URL, onProgress: @escaping (Double) -> Void) async throws -> URL {
        self.progressHandler = onProgress
        let config = URLSessionConfiguration.default
        config.waitsForConnectivity = true
        let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        self.session = session

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                self.continuation = continuation
                let task = session.downloadTask(with: url)
                task.resume()
            }
        } onCancel: { [weak self] in
            self?.session?.invalidateAndCancel()
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let progress = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        progressHandler?(min(1.0, max(0.0, progress)))
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        // Move to a unique temp path before URLSession deletes `location` upon return.
        let safeTemp = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        do {
            try FileManager.default.moveItem(at: location, to: safeTemp)
            continuation?.resume(returning: safeTemp)
        } catch {
            continuation?.resume(throwing: error)
        }
        continuation = nil
        session.finishTasksAndInvalidate()
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        guard let error else { return }
        continuation?.resume(throwing: error)
        continuation = nil
        session.finishTasksAndInvalidate()
    }
}

// MARK: - Errors

enum ModelDownloadError: LocalizedError {
    case invalidURL(String)
    case httpError(Int)
    case emptyManifest(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL(let url):
            return "Invalid model download URL: \(url)"
        case .httpError(let code):
            return "Model server returned HTTP \(code)."
        case .emptyManifest(let repo):
            return "No downloadable files found for \(repo)."
        }
    }
}
