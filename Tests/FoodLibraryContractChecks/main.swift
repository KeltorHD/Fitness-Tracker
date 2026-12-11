import FitLifeCore
import Foundation

@main struct FoodLibraryContractChecks {
  static func values() throws -> [TrainingValue] {
    func id(_ value: UInt8) -> UUID {
      UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, value))
    }
    let source = FoodProduct(
      id: "off:12345678", name: "Продукт", brand: "Бренд",
      per100Units: Nutrients(calories: 200, protein: 10, fat: 4, carbohydrates: 30),
      sourceURL: URL(string: "https://world.openfoodfacts.org/product/12345678"),
      barcode: "12345678",
      servings: [FoodServing(kind: .piece, amount: 50), FoodServing(kind: .pack, amount: 500)])
    let personal = SavedFoodProduct(id: id(1), product: source)
    let ingredient = FoodPortion(
      id: id(2), product: personal.product, amount: 250, servingKind: .pack)
    let recipe = FoodRecipe(
      id: id(3), name: "Каша", ingredients: [ingredient], yieldGrams: 1000, servingCount: 4,
      note: "Вес после приготовления")
    let portion = FoodPortion(
      id: id(4), product: try recipe.product(), amount: 375, servingKind: .serving)
    let entry = FoodEntry(
      id: id(5), date: Date(timeIntervalSince1970: 1_700_000_000.125), meal: .lunch, title: "Обед",
      portions: [portion])
    let values: [TrainingValue] = [
      .savedFoodProduct(personal), .foodRecipe(recipe), .foodEntry(entry),
      .nutritionProfile(NutritionProfile(goal: nil, favorites: [personal.product])),
    ]
    for value in values { try value.validate() }
    return values
  }
  static func main() throws {
    let values = try values()
    let args = CommandLine.arguments
    if args.count == 3, args[1] == "--write" {
      try TrainingCoding.encoder().encode(values).write(to: URL(fileURLWithPath: args[2]))
    } else if args.count == 3, args[1] == "--server-page" {
      let page = try TrainingCoding.decoder().decode(
        TrainingPage.self, from: Data(contentsOf: URL(fileURLWithPath: args[2])))
      guard page.changes.map(\.value) == values.map(Optional.some) else {
        throw TrainingSyncError.invalidData
      }
    } else {
      let data = try Data(
        contentsOf: URL(fileURLWithPath: "Tests/Server/Fixtures/food-library-contract.json"))
      guard try TrainingCoding.decoder().decode([TrainingValue].self, from: data) == values else {
        throw TrainingSyncError.invalidData
      }
    }
    print(
      "Personal foods/recipes: Swift serving definitions, finished yield and immutable meal snapshots verified."
    )
  }
}
