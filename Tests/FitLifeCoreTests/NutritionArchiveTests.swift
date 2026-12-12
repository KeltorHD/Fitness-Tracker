import Foundation
import Testing

@testable import FitLifeCore

private func archivedNutrition() throws -> NutritionSnapshot {
  let date = Date(timeIntervalSince1970: 1_700_000_000.125)
  let product = SavedFoodProduct(
    product: FoodProduct(
      name: "Тест", per100Units: Nutrients(calories: 100),
      servings: [FoodServing(kind: .piece, amount: 50)]))
  let recipe = FoodRecipe(
    name: "Рецепт", ingredients: [FoodPortion(product: product.product)],
    yieldGrams: 400, servingCount: 2, note: "Готовый вес")
  let entry = FoodEntry(
    date: date, meal: .lunch, title: "Еда",
    portions: [try FoodPortion(product: recipe.product()).settingQuantity(1.5, kind: .serving)],
    note: "Заметка", photo: Data([255, 216, 255, 0, 1]), isSavedMeal: true)
  let plan = SupplementPlan(
    prototype: SupplementEntry(date: date, kind: .creatine, amount: 3),
    startDate: date, timeZoneID: "Europe/Moscow", remindersEnabled: true)
  return NutritionSnapshot(
    entries: [entry], water: [WaterEntry(date: date, milliliters: 250)],
    supplements: [plan.intake(scheduledFor: date, takenAt: date.addingTimeInterval(60))],
    plans: [plan],
    profile: NutritionProfile(
      goal: NutritionGoal(calories: 2200, waterMilliliters: 2000), favorites: [product.product]),
    products: [product], recipes: [recipe])
}

@Test func nutritionArchiveRoundTripRetainsPhotosDatesUnitsRecipesAndReminderSettings() throws {
  let snapshot = try archivedNutrition()
  let archive = WorkoutArchive(
    workouts: [], templates: [],
    exportedAt: Date(timeIntervalSince1970: 1_700_000_000.125), nutrition: snapshot)
  let restored = try WorkoutArchiveCodec.decode(WorkoutArchiveCodec.encode(archive))
  #expect(restored == archive)
  #expect(restored.nutrition?.entries.first?.photo == snapshot.entries.first?.photo)
  let previous = WorkoutArchive(workouts: [], templates: [])
  #expect(try WorkoutArchiveCodec.decode(WorkoutArchiveCodec.encode(previous)).nutrition == nil)
  #expect(restored.version == 4 && restored.format == "com.fitlife.archive")
}

@Test @MainActor func nutritionArchiveImportIsAtomicAdditiveAndIdempotentAcrossAllKinds() throws {
  let snapshot = try archivedNutrition()
  let repository = MemoryWorkoutRepository()
  let first = try repository.importArchive(
    WorkoutArchive(workouts: [], templates: [], nutrition: snapshot))
  #expect(first.nutrition.addedRecords == 8 && first.hasChanges)
  let restored = try repository.nutritionSnapshot()
  #expect(restored == snapshot)
  var currentFood = try #require(snapshot.entries.first)
  currentFood.note = "Изменено после импорта"
  try repository.saveFoodEntry(currentFood)
  try repository.saveNutritionGoal(NutritionGoal(calories: 2500))
  let again = try repository.importArchive(
    WorkoutArchive(workouts: [], templates: [], nutrition: snapshot))
  #expect(!again.hasChanges && again.skippedExisting == 8)
  #expect(try repository.foodEntries() == [currentFood])
  #expect(try repository.nutritionGoal()?.calories == 2500)
}

@Test @MainActor
func nutritionArchiveMergesFavoritesAndPreservesCurrentGoalWithoutOverwritingProducts() throws {
  let snapshot = try archivedNutrition()
  let repository = MemoryWorkoutRepository()
  let existing = FoodProduct(name: "Существующий", per100Units: Nutrients(calories: 80))
  try repository.setFavoriteFoodProduct(existing, isFavorite: true)
  try repository.saveNutritionGoal(NutritionGoal(calories: 1800))
  let result = try repository.importArchive(
    WorkoutArchive(workouts: [], templates: [], nutrition: snapshot))
  #expect(result.nutrition.addedFavorites == 1 && !result.nutrition.addedGoal)
  #expect(
    try Set(repository.favoriteFoodProducts().map(\.id)) == [
      existing.id, snapshot.products[0].product.id,
    ])
  #expect(try repository.nutritionGoal()?.calories == 1800)
}

@Test @MainActor func invalidNutritionArchiveCannotPartiallyImportTrainingOrNutrition() throws {
  var snapshot = try archivedNutrition()
  snapshot.entries[0].portions[0].amount = 0
  let repository = MemoryWorkoutRepository()
  let workout = Workout(name: "Тест")
  #expect(throws: NutritionError.self) {
    try repository.importArchive(
      WorkoutArchive(workouts: [workout], templates: [], nutrition: snapshot))
  }
  #expect(try repository.workouts().isEmpty && repository.foodEntries().isEmpty)
  #expect(try repository.foodRecipes().isEmpty && repository.supplementPlans().isEmpty)
}

@Test @MainActor func nutritionArchiveFavoriteOverflowRejectsWholeTransaction() throws {
  let repository = MemoryWorkoutRepository()
  for index in 0..<500 {
    try repository.setFavoriteFoodProduct(
      FoodProduct(id: "favorite-\(index)", name: "Тест", per100Units: Nutrients()), isFavorite: true
    )
  }
  let snapshot = try archivedNutrition()
  #expect(throws: WorkoutArchiveError.tooManyNutritionRecords) {
    try repository.importArchive(
      WorkoutArchive(workouts: [Workout(name: "Тест")], templates: [], nutrition: snapshot))
  }
  #expect(try repository.favoriteFoodProducts().count == 500 && repository.workouts().isEmpty)
  #expect(try repository.foodEntries().isEmpty)
}

@Test func nutritionArchiveRejectsDuplicateIdsMissingCollectionsAndExcessiveCounts() throws {
  var snapshot = try archivedNutrition()
  snapshot.entries.append(snapshot.entries[0])
  #expect(throws: WorkoutArchiveError.duplicateID) {
    try WorkoutArchiveCodec.validate(
      WorkoutArchive(workouts: [], templates: [], nutrition: snapshot))
  }
  snapshot.entries = Array(repeating: snapshot.entries[0], count: 10_001)
  #expect(throws: WorkoutArchiveError.tooManyNutritionRecords) {
    try WorkoutArchiveCodec.validate(
      WorkoutArchive(workouts: [], templates: [], nutrition: snapshot))
  }
  let data = try WorkoutArchiveCodec.encode(
    WorkoutArchive(workouts: [], templates: [], nutrition: archivedNutrition()))
  var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
  var nutrition = try #require(object["nutrition"] as? [String: Any])
  nutrition.removeValue(forKey: "recipes")
  object["nutrition"] = nutrition
  #expect(throws: WorkoutArchiveError.invalidFile) {
    try WorkoutArchiveCodec.decode(JSONSerialization.data(withJSONObject: object))
  }
  var photoEntry = try archivedNutrition().entries[0]
  var photo = Data(repeating: 0, count: 600_000)
  photo.replaceSubrange(0..<3, with: [255, 216, 255])
  photoEntry.photo = photo
  let photoEntries = (0..<40).map { _ in photoEntry.repeated(on: photoEntry.date) }
  #expect(throws: WorkoutArchiveError.tooLarge) {
    try WorkoutArchiveCodec.encode(
      WorkoutArchive(
        workouts: [], templates: [],
        nutrition: NutritionSnapshot(entries: photoEntries)))
  }
}

@Test @MainActor func nutritionArchiveImportUsesCurrentWorkspaceAndNeverLeaksDemoOrAnotherAccount()
  throws
{
  let personal = MemoryWorkoutRepository()
  let workspace = WorkoutWorkspaceRepository(personal: personal)
  let archive = WorkoutArchive(workouts: [], templates: [], nutrition: try archivedNutrition())
  _ = try workspace.importArchive(archive)
  try workspace.activateTrainingAccount("one")
  try workspace.activateTrainingAccount("two")
  #expect(try workspace.nutritionRepository?.foodEntries().isEmpty == true)
  try workspace.openDemo(WorkoutArchive(workouts: [], templates: []))
  _ = try workspace.importArchive(archive)
  #expect(try workspace.nutritionRepository?.foodEntries().count == 1)
  _ = try workspace.closeDemo()
  #expect(try workspace.nutritionRepository?.foodEntries().isEmpty == true)
  try workspace.activateTrainingAccount("one")
  #expect(try workspace.nutritionRepository?.foodEntries() == archive.nutrition?.entries)
}
