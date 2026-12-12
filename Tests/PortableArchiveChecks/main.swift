import FitLifeCore
import Foundation

private func check(_ condition: Bool, file: StaticString = #file, line: UInt = #line) {
  precondition(condition, "Archive check failed", file: file, line: line)
}

private enum Failure: Error { case expected }

private struct ArchiveFiles: ArchiveFileHandling {
  let archive: WorkoutArchive
  func read(_ url: URL) async throws -> WorkoutArchive { archive }
  func encode(_ archive: WorkoutArchive) async throws -> Data {
    try WorkoutArchiveCodec.encode(archive)
  }
}

@MainActor private final class HeldArchiveFiles: ArchiveFileHandling {
  private(set) var requests: [CheckedContinuation<WorkoutArchive, any Error>] = []
  func read(_ url: URL) async throws -> WorkoutArchive {
    try await withCheckedThrowingContinuation { requests.append($0) }
  }
  func encode(_ archive: WorkoutArchive) async throws -> Data {
    try WorkoutArchiveCodec.encode(archive)
  }
  func waitForRead(_ count: Int) async { while requests.count < count { await Task.yield() } }
}

@main struct PortableArchiveChecks {
  @MainActor static func main() async throws {
    let data = try Data(
      contentsOf: URL(fileURLWithPath: "Tests/Server/Fixtures/nutrition-archive.json"))
    let archive = try WorkoutArchiveCodec.decode(data)
    let repository = MemoryWorkoutRepository()
    var workspace = UUID()
    var fail = false
    var commits = 0
    let model = ArchiveTransferViewModel(
      files: ArchiveFiles(archive: archive), snapshot: { archive },
      plan: {
        try ArchiveImportPlan(
          archive: $0, existingWorkouts: repository.workouts(), existingTemplates: [],
          existingNutrition: repository.nutritionSnapshot()
        ).summary
      },
      commit: {
        commits += 1
        if fail { throw Failure.expected }
        return try repository.importArchive($0)
      }, workspace: { workspace })
    model.selectFile(URL(fileURLWithPath: "/fixture.fitlife"))
    guard let request = model.request else { preconditionFailure("No request") }
    await model.load(request)
    check(model.preview?.summary.nutrition.addedRecords ?? 0 > 0)
    check(try repository.foodEntries().isEmpty)
    await model.confirmImport()
    check(commits == 0)
    model.requestImport()
    fail = true
    await model.confirmImport()
    check(model.preview != nil && model.errorMessage != nil && commits == 1)
    check(try repository.foodEntries().isEmpty)
    fail = false
    // Recompute after preview so changes made locally in the meantime are preserved.
    try repository.saveNutritionGoal(NutritionGoal(calories: 1900))
    model.requestImport()
    await model.confirmImport()
    check(model.preview == nil && model.notice != nil && commits == 2)
    check(try repository.nutritionGoal()?.calories == 1900)
    check(try repository.foodEntries().count == archive.nutrition?.entries.count)
    check(try repository.foodRecipes().count == archive.nutrition?.recipes.count)
    await model.confirmImport()
    check(commits == 2)

    model.present(content: .nutrition)
    model.prepareExport()
    check(model.exportDocument?.archive.nutrition == archive.nutrition)
    check(model.exportDocument?.archive.workouts.isEmpty == true)
    check(model.exportDocument?.archive.bodyWeights.isEmpty == true)
    model.exportCancelled()
    check(model.notice == nil)
    model.present(content: .training)
    model.prepareExport()
    check(model.exportDocument?.archive.nutrition == nil)
    model.present(workout: Workout(name: "Тест", startedAt: Date(timeIntervalSince1970: 100)))
    model.prepareExport()
    check(
      model.exportDocument?.archive.nutrition == nil
        && model.exportDocument?.archive.workouts.count == 1)
    model.present()
    model.prepareExport()
    check(model.exportDocument?.archive == archive)

    guard let water = archive.nutrition?.water.first else {
      preconditionFailure("No water fixture")
    }
    try repository.deleteWaterEntry(id: water.id)
    model.selectFile(URL(fileURLWithPath: "/stale.fitlife"))
    guard let stale = model.request else { preconditionFailure("No request") }
    await model.load(stale)
    model.requestImport()
    workspace = UUID()
    await model.confirmImport()
    check(commits == 2 && model.errorMessage == ArchiveFileError.workspaceChanged.errorDescription)
    try await staleReads(archive)
    print(
      "Archive presentation: export scopes, explicit import, failures/retry, recomputed merge, duplicate confirmation, stale reads and account guards passed (no Apple SDK)."
    )
  }

  @MainActor private static func staleReads(_ archive: WorkoutArchive) async throws {
    var workspace = UUID()
    let files = HeldArchiveFiles()
    let model = ArchiveTransferViewModel(
      files: files, snapshot: { archive },
      plan: {
        try ArchiveImportPlan(archive: $0, existingWorkouts: [], existingTemplates: []).summary
      },
      commit: { _ in preconditionFailure("Unexpected import") }, workspace: { workspace })
    model.selectFile(URL(fileURLWithPath: "/old.fitlife"))
    guard let old = model.request else { preconditionFailure("No request") }
    let readingOld = Task { await model.load(old) }
    await files.waitForRead(1)
    model.selectFile(URL(fileURLWithPath: "/new.fitlife"))
    guard let new = model.request else { preconditionFailure("No request") }
    let readingNew = Task { await model.load(new) }
    await files.waitForRead(2)
    files.requests[0].resume(returning: archive)
    await readingOld.value
    check(model.isLoading && model.preview == nil)
    workspace = UUID()
    files.requests[1].resume(returning: archive)
    await readingNew.value
    check(model.preview == nil && model.errorMessage != nil && !model.isLoading)
    model.selectFile(URL(fileURLWithPath: "/dismissed.fitlife"))
    guard let dismissed = model.request else { preconditionFailure("No request") }
    let readingDismissed = Task { await model.load(dismissed) }
    await files.waitForRead(3)
    model.dismissForNavigation()
    files.requests[2].resume(returning: archive)
    await readingDismissed.value
    check(model.preview == nil && model.request == nil && !model.isLoading)
  }
}
