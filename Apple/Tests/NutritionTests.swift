import FitLifeCore
import ImageIO
import SwiftData
import UIKit
import XCTest

@testable import FitLife

@MainActor final class NutritionTests: XCTestCase {
  func testPersonalFoodAndRecipePersistWithoutMutatingMealHistoryAcrossAccounts() throws {
    let repository = try SwiftDataWorkoutRepository(inMemory: true)
    let personal = SavedFoodProduct(
      product: FoodProduct(
        name: "Продукт",
        per100Units: Nutrients(calories: 200, protein: 10, fat: 4, carbohydrates: 30),
        servings: [FoodServing(kind: .piece, amount: 50)]))
    let ingredient = try FoodPortion(product: personal.product).settingQuantity(2, kind: .piece)
    let recipe = FoodRecipe(
      name: "Рецепт", ingredients: [ingredient], yieldGrams: 400, servingCount: 2)
    let meal = FoodEntry(
      title: "Еда",
      portions: [try FoodPortion(product: recipe.product()).settingQuantity(1, kind: .serving)])
    try repository.saveFoodProduct(personal)
    try repository.saveFoodRecipe(recipe)
    try repository.saveFoodEntry(meal)
    XCTAssertEqual(try repository.savedFoodProducts(), [personal])
    XCTAssertEqual(try repository.foodRecipes(), [recipe])
    var changed = personal
    changed.product.per100Units.calories = 1
    try repository.saveFoodProduct(changed)
    XCTAssertEqual(try repository.foodRecipes(), [recipe])
    XCTAssertEqual(try repository.foodEntries(), [meal])
    try repository.activateTrainingAccount("account-one")
    try repository.activateTrainingAccount("account-two")
    XCTAssertTrue(try repository.savedFoodProducts().isEmpty)
    XCTAssertTrue(try repository.foodRecipes().isEmpty)
    try repository.activateTrainingAccount("account-one")
    try repository.deleteFoodProduct(id: personal.id)
    try repository.deleteFoodRecipe(id: recipe.id)
    XCTAssertEqual(try repository.foodEntries(), [meal])
  }

  func testFoodCatalogIsBundledWithTheAppAndSearchesWithoutHTTP() async throws {
    let client = BundledFoodSearchClient()
    let products = try await client.search("гречневая каша", preferRussian: true)
    XCTAssertEqual(products.first?.id, "usda:170686")
    XCTAssertNotNil(
      Bundle.main.url(forResource: "LICENSE", withExtension: "txt", subdirectory: "FoodCatalog"))
  }

  func testSupplementPersistencePreservesFoodWaterAndWorkoutRecords() throws {
    let repository = try SwiftDataWorkoutRepository(inMemory: true)
    let workout = Workout(name: "Workout")
    try repository.save(workout)
    let food = FoodEntry(
      title: "Food",
      portions: [
        FoodPortion(product: FoodProduct(name: "Food", per100Units: Nutrients(calories: 100)))
      ])
    let water = WaterEntry(milliliters: 250)
    try repository.saveFoodEntry(food)
    try repository.saveWaterEntry(water)
    var intake = SupplementEntry(
      kind: .protein, amount: 30,
      nutritionPerBasis: Nutrients(calories: 400, protein: 80))
    try repository.saveSupplementEntry(intake)
    try repository.saveSupplementEntry(intake)
    XCTAssertEqual(try repository.supplementEntries(), [intake])
    intake.amount = 60
    intake.note = "Edited"
    try repository.saveSupplementEntry(intake)
    XCTAssertEqual(try repository.supplementEntries(), [intake])
    var invalid = intake
    invalid.amount = 0
    XCTAssertThrowsError(try repository.saveSupplementEntry(invalid))
    XCTAssertEqual(try repository.supplementEntries(), [intake])
    try repository.deleteSupplementEntry(id: intake.id)
    XCTAssertTrue(try repository.supplementEntries().isEmpty)
    XCTAssertEqual(try repository.foodEntries(), [food])
    XCTAssertEqual(try repository.waterEntries(), [water])
    XCTAssertEqual(try repository.workouts(), [workout])
  }

  func testSupplementCorruptionIsReportedWithoutResettingTheStore() throws {
    let repository = try SwiftDataWorkoutRepository(inMemory: true)
    let intake = SupplementEntry(kind: .creatine, amount: 5)
    let context = ModelContext(repository.container)
    context.insert(
      StoredRecord(
        id: UUID(), kind: "supplementEntry",
        payload: try JSONEncoder().encode(intake)))
    try context.save()
    XCTAssertThrowsError(try repository.supplementEntries())
    let records = try context.fetch(FetchDescriptor<StoredRecord>())
    XCTAssertEqual(records.filter { $0.kind == "supplementEntry" }.count, 1)
  }

  func testNewNutritionRecordsAndBatchValidationPreserveStoredHistory() throws {
    let repository = try SwiftDataWorkoutRepository(inMemory: true)
    let product = FoodProduct(id: "12345678", name: "Food", per100Units: Nutrients(calories: 200))
    let entry = FoodEntry(title: "Food", portions: [FoodPortion(product: product)])
    try repository.saveFoodEntry(entry)
    try repository.setFavoriteFoodProduct(product, isFavorite: true)
    let water = WaterEntry(milliliters: 250)
    try repository.saveWaterEntry(water)
    XCTAssertEqual(try repository.waterEntries(), [water])
    XCTAssertEqual(try repository.favoriteFoodProducts(), [product])
    let copy = entry.repeated(on: entry.date)
    var invalid = copy.repeated(on: entry.date)
    invalid.portions[0].amount = -1
    XCTAssertThrowsError(try repository.saveFoodEntries([copy, invalid]))
    XCTAssertEqual(try repository.foodEntries(), [entry])
    try repository.saveFoodEntries([copy])
    XCTAssertEqual(try repository.foodEntries().count, 2)
    try repository.deleteWaterEntry(id: water.id)
    XCTAssertTrue(try repository.waterEntries().isEmpty)
    try repository.deleteFoodEntry(id: entry.id)
    XCTAssertEqual(try repository.favoriteFoodProducts(), [product])
    try repository.setFavoriteFoodProduct(product, isFavorite: false)
    XCTAssertTrue(try repository.favoriteFoodProducts().isEmpty)
  }

  func testSwiftDataFoodAndGoalRoundTripWithoutChangingWorkoutRecords() throws {
    let repository = try SwiftDataWorkoutRepository(inMemory: true)
    let workout = Workout(name: "Workout")
    try repository.save(workout)
    let product = FoodProduct(
      name: "Food", per100Units: Nutrients(calories: 120, protein: 5, fat: 4, carbohydrates: 16))
    var entry = FoodEntry(title: "Snack", portions: [FoodPortion(product: product, amount: 150)])
    try repository.saveFoodEntry(entry)
    entry.note = "Edited"
    try repository.saveFoodEntry(entry)
    XCTAssertEqual(try repository.foodEntries(), [entry])
    var invalid = entry
    invalid.portions[0].amount = -1
    XCTAssertThrowsError(try repository.saveFoodEntry(invalid))
    XCTAssertEqual(try repository.foodEntries(), [entry])
    let goal = NutritionGoal(calories: 2100, protein: 120)
    try repository.saveNutritionGoal(goal)
    XCTAssertEqual(try repository.nutritionGoal(), goal)
    try repository.saveNutritionGoal(nil)
    XCTAssertNil(try repository.nutritionGoal())
    try repository.deleteFoodEntry(id: entry.id)
    XCTAssertTrue(try repository.foodEntries().isEmpty)
    XCTAssertEqual(try repository.workouts(), [workout])
  }

  func testPhotoIsResizedAndReencodedWithoutLocationMetadata() async throws {
    let renderer = UIGraphicsImageRenderer(size: CGSize(width: 2000, height: 1600))
    let image = renderer.image { context in
      UIColor.orange.setFill()
      context.fill(CGRect(x: 0, y: 0, width: 2000, height: 1600))
    }
    let input = try XCTUnwrap(image.jpegData(compressionQuality: 0.95))
    let original = try XCTUnwrap(CGImageSourceCreateWithData(input as CFData, nil))
    let tagged = NSMutableData()
    let destination = try XCTUnwrap(
      CGImageDestinationCreateWithData(tagged as CFMutableData, "public.jpeg" as CFString, 1, nil))
    CGImageDestinationAddImageFromSource(
      destination, original, 0,
      [
        kCGImagePropertyGPSDictionary: [
          kCGImagePropertyGPSLatitude: 12.0,
          kCGImagePropertyGPSLatitudeRef: "N", kCGImagePropertyGPSLongitude: 34.0,
          kCGImagePropertyGPSLongitudeRef: "E",
        ]
      ] as CFDictionary)
    XCTAssertTrue(CGImageDestinationFinalize(destination))
    let output = try await MealPhotoProcessor().jpeg(from: tagged as Data)
    XCTAssertLessThanOrEqual(output.count, 600_000)
    let source = try XCTUnwrap(CGImageSourceCreateWithData(output as CFData, nil))
    let properties = try XCTUnwrap(
      CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    XCTAssertNil(properties[kCGImagePropertyGPSDictionary])
    XCTAssertLessThanOrEqual(try XCTUnwrap(properties[kCGImagePropertyPixelWidth] as? Int), 1280)
    XCTAssertLessThanOrEqual(try XCTUnwrap(properties[kCGImagePropertyPixelHeight] as? Int), 1280)
    let entry = FoodEntry(title: "Photo", photo: output)
    try entry.validate()
    XCTAssertTrue(entry.needsNutrition)
    do {
      _ = try await MealPhotoProcessor().jpeg(from: Data([1, 2, 3]))
      XCTFail("Expected corrupt photo rejection")
    } catch is NutritionError {
      // Expected invalid image rejection.
    }
  }

  func testFoodEditorCancellationDoesNotMutatePersistedEntry() throws {
    let repository = MemoryNutritionRepository()
    let product = FoodProduct(name: "Food", per100Units: Nutrients(calories: 100))
    let entry = FoodEntry(title: "Original", portions: [FoodPortion(product: product)])
    try repository.saveFoodEntry(entry)
    let editor = FoodEntryEditorModel(entry: entry)
    editor.entry.title = "Draft"
    try editor.add(product, amount: 150)
    XCTAssertEqual(try repository.foodEntries(), [entry])
    XCTAssertEqual(try editor.validatedEntry().nutrients.calories, 250)
  }
}
