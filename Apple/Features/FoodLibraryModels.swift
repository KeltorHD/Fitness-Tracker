import FitLifeCore
import Foundation
import Observation

@MainActor @Observable final class FoodProductEditorModel {
  private let original: SavedFoodProduct
  var name: String
  var brand: String
  var barcode: String
  var unit: FoodQuantityUnit
  var calories: String
  var protein: String
  var fat: String
  var carbs: String
  var piece = ""
  var pack = ""
  var serving = ""
  var quantity = "100"
  var quantityKind: FoodServingKind?
  var error: String?

  init(product: SavedFoodProduct) {
    original = product
    let value = product.product
    name = value.name
    brand = value.brand
    barcode = value.barcode ?? ""
    unit = value.unit
    let isNew = value.name.isEmpty
    calories = isNew ? "" : String(value.per100Units.calories)
    protein = isNew ? "" : String(value.per100Units.protein)
    fat = isNew ? "" : String(value.per100Units.fat)
    carbs = isNew ? "" : String(value.per100Units.carbohydrates)
    for size in value.servings ?? [] {
      switch size.kind {
      case .piece: piece = String(size.amount)
      case .pack: pack = String(size.amount)
      case .serving: serving = String(size.amount)
      }
    }
  }
  func validatedProduct() throws -> SavedFoodProduct {
    var value = original.product
    value.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    value.brand = brand.trimmingCharacters(in: .whitespacesAndNewlines)
    value.unit = unit
    let code = barcode.trimmingCharacters(in: .whitespacesAndNewlines)
    guard code.isEmpty || FoodBarcode.normalized(code) != nil else {
      throw FoodSearchError.invalidQuery
    }
    value.barcode = code.isEmpty ? nil : code
    value.per100Units = try Nutrients(
      calories: NutritionInput.number(calories), protein: NutritionInput.number(protein),
      fat: NutritionInput.number(fat), carbohydrates: NutritionInput.number(carbs))
    var sizes: [FoodServing] = []
    for (kind, text) in [(FoodServingKind.piece, piece), (.pack, pack), (.serving, serving)] {
      if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        sizes.append(FoodServing(kind: kind, amount: try NutritionInput.number(text)))
      }
    }
    value.servings = sizes.isEmpty ? nil : sizes
    let result = SavedFoodProduct(id: original.id, product: value)
    try result.validate()
    return result
  }
  func validatedPortion(product: FoodProduct) throws -> FoodPortion {
    try FoodPortion(product: product).settingQuantity(
      NutritionInput.number(quantity), kind: quantityKind)
  }
}

@MainActor @Observable final class FoodRecipeEditorModel {
  var recipe: FoodRecipe
  var yieldText: String
  var countText: String
  var error: String?
  init(recipe: FoodRecipe) {
    self.recipe = recipe
    yieldText = recipe.yieldGrams > 0 ? String(recipe.yieldGrams) : ""
    countText = recipe.servingCount.map(String.init) ?? ""
  }
  func add(_ portion: FoodPortion) throws {
    try portion.validate()
    guard recipe.ingredients.count < 100 else { throw NutritionError.invalidRecipe }
    var copy = portion
    copy.id = UUID()
    recipe.ingredients.append(copy)
  }
  func replaceProduct(_ product: FoodProduct, portionID: UUID) {
    guard let index = recipe.ingredients.firstIndex(where: { $0.id == portionID }) else { return }
    recipe.ingredients[index] = recipe.ingredients[index].replacingProduct(product)
  }
  func validatedRecipe() throws -> FoodRecipe {
    var value = recipe
    value.yieldGrams = try NutritionInput.number(yieldText)
    let count = countText.trimmingCharacters(in: .whitespacesAndNewlines)
    if count.isEmpty {
      value.servingCount = nil
    } else {
      guard count.allSatisfy({ $0.isASCII && $0.isNumber }), let number = Int(count) else {
        throw NutritionError.invalidRecipe
      }
      value.servingCount = number
    }
    try value.validate()
    return value
  }
}
