import FitLifeCore
import Foundation
import Observation

struct ArchiveReadRequest: Identifiable {
  let id = UUID()
  let url: URL
}

struct ArchiveImportPreview {
  let archive: WorkoutArchive
  let fileName: String
  let summary: ArchiveImportSummary
  let unknownDurationCount: Int
  let cancelledCount: Int
  init(archive: WorkoutArchive, fileName: String, summary: ArchiveImportSummary) {
    self.archive = archive
    self.fileName = fileName
    self.summary = summary
    unknownDurationCount = archive.workouts.filter { $0.durationIsKnown == false }.count
    cancelledCount = archive.workouts.filter { $0.status == .cancelled }.count
  }
}

@MainActor @Observable final class ArchiveTransferViewModel {
  var isPresented = false
  var showingImporter = false
  var showingExporter = false
  var format = ArchiveExportFormat.fitLife
  var content = ArchiveExportContent.all
  private(set) var workout: Workout?
  private(set) var request: ArchiveReadRequest?
  private(set) var commitRequestID: UUID?
  private(set) var preview: ArchiveImportPreview?
  private(set) var exportDocument: ArchiveDocument?
  private(set) var isLoading = false
  private(set) var isSaving = false
  private(set) var errorMessage: String?
  private var importResult: ArchiveImportSummary?
  private var exported = false
  var notice: String? {
    if let result = importResult {
      if result.nutrition.addedRecords > 0 {
        return L10n.format(
          "Добавлено: тренировок %@, планов %@, записей веса %@, элементов питания %@. Пропущено: %@.",
          String(result.addedWorkouts), String(result.addedTemplates),
          String(result.addedBodyWeights),
          String(result.nutrition.addedRecords),
          String(result.skippedExisting + result.skippedUnfinished))
      }
      return L10n.format(
        "Добавлено тренировок: %@, планов: %@, записей веса: %@. Пропущено: %@.",
        String(result.addedWorkouts),
        String(result.addedTemplates), String(result.addedBodyWeights),
        String(result.skippedExisting + result.skippedUnfinished))
    }
    return exported ? L10n.text("Файл сохранён.") : nil
  }
  @ObservationIgnored private let files: any ArchiveFileHandling
  @ObservationIgnored private let snapshot: () throws -> WorkoutArchive
  @ObservationIgnored private let plan: (WorkoutArchive) throws -> ArchiveImportSummary
  @ObservationIgnored private let commit: (WorkoutArchive) throws -> ArchiveImportSummary
  @ObservationIgnored private var pendingOpenURL: URL?
  @ObservationIgnored private let workspace: () -> UUID
  private var requestWorkspaceID: UUID?

  init(
    files: any ArchiveFileHandling,
    snapshot: @escaping () throws -> WorkoutArchive,
    plan: @escaping (WorkoutArchive) throws -> ArchiveImportSummary,
    commit: @escaping (WorkoutArchive) throws -> ArchiveImportSummary,
    workspace: (() -> UUID)? = nil
  ) {
    self.files = files
    self.snapshot = snapshot
    self.plan = plan
    self.commit = commit
    let initialWorkspaceID = UUID()
    self.workspace = workspace ?? { initialWorkspaceID }
  }

  func present(
    workout: Workout? = nil, format: ArchiveExportFormat = .fitLife,
    content: ArchiveExportContent = .all
  ) {
    guard !isSaving else { return }
    cancelReading()
    self.workout = workout
    self.format = format
    self.content = content
    importResult = nil
    exported = false
    errorMessage = nil
    isPresented = true
    requestWorkspaceID = workspace()
  }

  func openFile(_ url: URL) {
    guard !isSaving else {
      pendingOpenURL = url
      return
    }
    workout = nil
    isPresented = true
    selectFile(url)
  }

  func presentBackup(_ archive: WorkoutArchive) throws {
    guard !isSaving else { throw ArchiveFileError.unreadable }
    try WorkoutArchiveCodec.validate(archive)
    let summary = try plan(archive)
    present()
    preview = ArchiveImportPreview(
      archive: archive, fileName: "FitLife-Backup.fitlife", summary: summary)
  }

  func selectFile(_ url: URL) {
    guard !isSaving else { return }
    preview = nil
    commitRequestID = nil
    importResult = nil
    exported = false
    errorMessage = nil
    request = ArchiveReadRequest(url: url)
    requestWorkspaceID = workspace()
    isLoading = true
  }

  func cancelReading() {
    request = nil
    preview = nil
    isLoading = false
    commitRequestID = nil
    errorMessage = nil
  }

  func dismissForNavigation() {
    isPresented = false
    showingImporter = false
    showingExporter = false
    exportDocument = nil
    pendingOpenURL = nil
    if !isSaving { cancelReading() }
  }

  func load(_ request: ArchiveReadRequest) async {
    guard self.request?.id == request.id else { return }
    isLoading = true
    defer { if self.request?.id == request.id { isLoading = false } }
    do {
      let archive = try await files.read(request.url)
      try Task.checkCancellation()
      guard self.request?.id == request.id else { return }
      guard requestWorkspaceID == workspace() else { throw ArchiveFileError.workspaceChanged }
      let summary = try plan(archive)
      preview = ArchiveImportPreview(
        archive: archive, fileName: request.url.lastPathComponent, summary: summary)
    } catch {
      guard self.request?.id == request.id, !Task.isCancelled, !(error is CancellationError) else {
        return
      }
      fail(
        error, operation: "readArchive",
        fallback: "Не удалось прочитать файл. Попробуйте выбрать его ещё раз.")
    }
  }

  func requestImport() {
    if preview?.summary.hasChanges == true && !isSaving && !isLoading { commitRequestID = UUID() }
  }

  func confirmImport() async {
    guard let preview, let requestID = commitRequestID, !isSaving else { return }
    isSaving = true
    errorMessage = nil
    defer {
      isSaving = false
      if commitRequestID == requestID { commitRequestID = nil }
      if let url = pendingOpenURL {
        pendingOpenURL = nil
        openFile(url)
      }
    }
    await Task.yield()
    guard !Task.isCancelled, commitRequestID == requestID else { return }
    do {
      guard requestWorkspaceID == workspace() else { throw ArchiveFileError.workspaceChanged }
      let result = try commit(preview.archive)
      self.preview = nil
      request = nil
      importResult = result
    } catch {
      fail(
        error, operation: "importArchive",
        fallback: "Не удалось сохранить импорт. Попробуйте ещё раз.")
    }
  }

  func prepareExport() {
    guard !isSaving, !isLoading else { return }
    errorMessage = nil
    importResult = nil
    exported = false
    do {
      let original = try workout.map { WorkoutArchive(workouts: [$0], templates: []) } ?? snapshot()
      let archive: WorkoutArchive
      if workout != nil || content == .all {
        archive = original
      } else if content == .nutrition {
        guard let nutrition = original.nutrition else { throw ArchiveFileError.unreadable }
        archive = WorkoutArchive(
          workouts: [], templates: [], exportedAt: original.exportedAt,
          nutrition: nutrition)
      } else {
        archive = WorkoutArchive(
          workouts: original.workouts, templates: original.templates,
          bodyWeights: original.bodyWeights, exportedAt: original.exportedAt)
      }
      try WorkoutArchiveCodec.validate(archive)
      exportDocument = ArchiveDocument(archive: archive, files: files, format: format)
      showingExporter = true
    } catch {
      fail(
        error, operation: "prepareArchiveExport",
        fallback: "Не удалось подготовить файл. Попробуйте ещё раз.")
    }
  }

  func exportCompleted(_ result: Result<URL, any Error>) {
    exportDocument = nil
    switch result {
    case .success: exported = true
    case .failure(let error):
      if (error as NSError).domain == NSCocoaErrorDomain
        && (error as NSError).code == NSUserCancelledError
      {
        return
      }
      fail(
        error, operation: "exportArchive",
        fallback: "Не удалось сохранить файл. Выберите другое место или повторите попытку.")
    }
  }

  func exportCancelled() { exportDocument = nil }

  func pickerFailed(_ error: any Error) {
    fail(
      error, operation: "selectArchive",
      fallback: "Не удалось открыть выбранный файл. Попробуйте ещё раз.")
  }

  private func fail(_ error: any Error, operation: String, fallback: String) {
    errorMessage = AppErrorReporter.message(for: error, operation: operation, fallback: fallback)
  }
}
