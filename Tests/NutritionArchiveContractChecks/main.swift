import FitLifeCore
import Foundation

@main struct NutritionArchiveContractChecks {
  @MainActor static func archive() throws -> WorkoutArchive {
    let repository = MemoryWorkoutRepository()
    var values: [TrainingValue] = []
    for file in ["nutrition-contract", "food-library-contract"] {
      let data = try Data(contentsOf: URL(fileURLWithPath: "Tests/Server/Fixtures/\(file).json"))
      values += try TrainingCoding.decoder().decode([TrainingValue].self, from: data).filter {
        file == "nutrition-contract" || $0.key.kind != .nutritionProfile
      }
    }
    try repository.applyTrainingChanges(
      values.map { try TrainingChange(key: $0.key, revision: 1, value: $0) })
    return try WorkoutArchive(
      workouts: [], templates: [], exportedAt: Date(timeIntervalSince1970: 1_700_000_000.125),
      nutrition: repository.nutritionSnapshot())
  }
  @MainActor static func main() throws {
    let archive = try archive()
    let arguments = CommandLine.arguments
    if arguments.count == 3 && arguments[1] == "--write" {
      try WorkoutArchiveCodec.encode(archive).write(to: URL(fileURLWithPath: arguments[2]))
    } else if arguments.count == 3 && arguments[1] == "--server-page" {
      let page = try TrainingCoding.decoder().decode(
        TrainingPage.self, from: Data(contentsOf: URL(fileURLWithPath: arguments[2])))
      let expected = Dictionary(
        uniqueKeysWithValues: (archive.nutrition?.values ?? []).map { ($0.key, $0) })
      let actual = Dictionary(
        uniqueKeysWithValues: page.changes.compactMap { change in
          change.value.map { (change.key, $0) }
        })
      guard expected == actual else { throw TrainingSyncError.invalidData }
    } else {
      let data = try Data(
        contentsOf: URL(fileURLWithPath: "Tests/Server/Fixtures/nutrition-archive.json"))
      let stored = try WorkoutArchiveCodec.decode(data)
      guard
        stored.nutrition?.values.sorted(by: order) == archive.nutrition?.values.sorted(by: order)
      else { throw TrainingSyncError.invalidData }
    }
    print(
      "Nutrition archive: current v4 includes all nutrition kinds, photos, named portions and original IDs."
    )
  }
  static func order(_ lhs: TrainingValue, _ rhs: TrainingValue) -> Bool {
    lhs.key.kind.rawValue == rhs.key.kind.rawValue
      ? lhs.key.id.uuidString < rhs.key.id.uuidString
      : lhs.key.kind.rawValue < rhs.key.kind.rawValue
  }
}
