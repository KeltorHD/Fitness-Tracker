import FitLifeCore
import Foundation

protocol ArchiveFileHandling: Sendable {
  func read(_ url: URL) async throws -> WorkoutArchive
  func encode(_ archive: WorkoutArchive) async throws -> Data
}

enum ArchiveFileError: Error, LocalizedError {
  case unsupportedFile, unreadable, workspaceChanged
  var errorDescription: String? {
    switch self {
    case .unsupportedFile: "Выберите файл .fitlife, .json или .csv."
    case .unreadable: "Не удалось прочитать файл. Проверьте, что он доступен на устройстве."
    case .workspaceChanged: "Профиль изменился. Откройте файл заново перед импортом."
    }
  }
}

enum ArchiveExportFormat: String, CaseIterable, Identifiable, Sendable {
  case fitLife, json
  var id: Self { self }
  var title: String { self == .json ? "JSON (.json)" : "FitLife (.fitlife)" }
}

enum ArchiveExportContent: String, CaseIterable, Identifiable, Sendable {
  case all, nutrition, training
  var id: Self { self }
  var title: String {
    switch self {
    case .all: "Тренировки и питание"
    case .nutrition: "Только питание"
    case .training: "Только тренировки"
    }
  }
}

struct ArchiveDocument: Sendable {
  let archive: WorkoutArchive
  let files: any ArchiveFileHandling
  let format: ArchiveExportFormat
}
