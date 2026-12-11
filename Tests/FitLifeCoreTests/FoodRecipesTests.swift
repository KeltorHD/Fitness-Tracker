import Foundation
import Testing

@testable import FitLifeCore

private func recipeIngredient() -> FoodProduct {
  FoodProduct(
    name: "Крупа", per100Units: Nutrients(calories: 200, protein: 10, fat: 4, carbohydrates: 30),
    servings: [FoodServing(kind: .piece, amount: 50), FoodServing(kind: .pack, amount: 500)])
}

@Test func namedFoodQuantitiesKeepCanonicalAmountsAndRejectUnknownWeights() throws {
  let product = recipeIngredient()
  let portion = try FoodPortion(product: product).settingQuantity(2, kind: .piece)
  #expect(portion.amount == 100 && portion.quantity == 2 && portion.nutrients.calories == 200)
  let pack = try portion.settingQuantity(0.5, kind: .pack)
  #expect(pack.amount == 250 && pack.nutrients.calories == 500)
  #expect(throws: NutritionError.self) { try portion.settingQuantity(1, kind: .serving) }
  for amount in [0, -1, Double.nan, Double.infinity, 10_001] {
    #expect(throws: NutritionError.self) {
      try FoodServing(kind: .piece, amount: amount).validate()
    }
  }
  var repeated = product
  repeated.servings = [
    FoodServing(kind: .piece, amount: 20), FoodServing(kind: .piece, amount: 30),
  ]
  #expect(throws: NutritionError.self) { try repeated.validate() }
}

@Test func correctingAProductPreservesHistoryAndRequiresAmountAfterUnitChange() throws {
  let original = try FoodPortion(product: recipeIngredient()).settingQuantity(2, kind: .piece)
  var changed = original.product
  changed.per100Units.calories = 100
  changed.servings = [FoodServing(kind: .piece, amount: 60)]
  let updated = original.replacingProduct(changed)
  #expect(original.amount == 100 && original.nutrients.calories == 200)
  #expect(updated.quantity == 2 && updated.amount == 120 && updated.nutrients.calories == 120)
  changed.unit = .milliliters
  let unresolved = updated.replacingProduct(changed)
  #expect(unresolved.amount.isNaN && unresolved.servingKind == nil)
  #expect(throws: NutritionError.self) { try unresolved.validate() }
}

@Test func recipeUsesFinishedWeightAndExplicitPortionsInsteadOfIngredientMass() throws {
  let recipe = FoodRecipe(
    name: "Каша", ingredients: [FoodPortion(product: recipeIngredient(), amount: 250)],
    yieldGrams: 1000, servingCount: 4)
  try recipe.validate()
  let product = try recipe.product()
  #expect(recipe.total.calories == 500 && product.per100Units.calories == 50)
  let portion = try FoodPortion(product: product).settingQuantity(1.5, kind: .serving)
  #expect(portion.amount == 375 && portion.nutrients.calories == 187.5)
  let entry = FoodEntry(
    date: Date(timeIntervalSince1970: 1_700_000_000.125), title: "Каша", portions: [portion])
  #expect(entry.repeated(on: entry.date).portions.first?.servingKind == .serving)
  for yield in [0, -1, Double.nan, Double.infinity, 0.001, 100_001] {
    var invalid = recipe
    invalid.yieldGrams = yield
    #expect(throws: NutritionError.self) { try invalid.validate() }
  }
  var incomplete = recipe
  incomplete.ingredients = []
  #expect(throws: NutritionError.self) { try incomplete.product() }
  incomplete.ingredients = [FoodPortion(product: recipeIngredient(), amount: .nan)]
  #expect(throws: NutritionError.self) { try incomplete.product() }
}

@Test func previousFoodPayloadsDecodeWithoutNamedServingMetadata() throws {
  let product = FoodProduct(name: "Вода", per100Units: Nutrients())
  let portion = FoodPortion(product: product, amount: 100)
  let encoded = try JSONEncoder().encode(portion)
  #expect(!String(decoding: encoded, as: UTF8.self).contains("servings"))
  let decoded = try JSONDecoder().decode(FoodPortion.self, from: encoded)
  #expect(decoded.servingKind == nil && decoded.product.servings == nil)
}

@Test @MainActor func personalFoodAndRecipesAreAccountScopedAndDeletionPreservesEntries() throws {
  let repository = MemoryWorkoutRepository()
  let personal = SavedFoodProduct(product: recipeIngredient())
  let recipe = FoodRecipe(
    name: "Каша", ingredients: [FoodPortion(product: personal.product)], yieldGrams: 400)
  try repository.saveFoodProduct(personal)
  try repository.saveFoodRecipe(recipe)
  let entry = FoodEntry(title: "Обед", portions: [FoodPortion(product: try recipe.product())])
  try repository.saveFoodEntry(entry)
  try repository.activateTrainingAccount("account-one")
  #expect(try repository.savedFoodProducts() == [personal])
  try repository.activateTrainingAccount("account-two")
  #expect(try repository.foodRecipes().isEmpty && repository.savedFoodProducts().isEmpty)
  try repository.activateTrainingAccount("account-one")
  try repository.deleteFoodProduct(id: personal.id)
  try repository.deleteFoodRecipe(id: recipe.id)
  #expect(try repository.foodEntries() == [entry])
}
