import Foundation

public enum FoodServingKind: String, Codable, CaseIterable, Sendable {
  case piece, pack, serving
  public var title: String {
    switch self {
    case .piece: "Штука"
    case .pack: "Упаковка"
    case .serving: "Порция"
    }
  }
}

/// Amount is always in the product's grams or milliliters; no implicit density or weight.
public struct FoodServing: Codable, Equatable, Sendable {
  public var kind: FoodServingKind
  public var amount: Double
  public init(kind: FoodServingKind, amount: Double) {
    self.kind = kind
    self.amount = amount
  }
  public func validate() throws {
    guard amount.isFinite, amount > 0, amount <= 10_000 else { throw NutritionError.invalidServing }
  }
}

/// A personal correction has its own identity and never changes historical catalog snapshots.
public struct SavedFoodProduct: Codable, Equatable, Identifiable, Sendable {
  public var id: UUID
  public var product: FoodProduct
  public init(id: UUID = UUID(), product: FoodProduct) {
    let legacyID = product.id.hasPrefix("off:") ? String(product.id.dropFirst(4)) : product.id
    self.id = id
    self.product = FoodProduct(
      id: "personal:" + id.uuidString.lowercased(), name: product.name,
      brand: product.brand, per100Units: product.per100Units, unit: product.unit,
      imageURL: product.imageURL, sourceURL: product.sourceURL,
      barcode: product.barcode ?? FoodBarcode.normalized(legacyID), servings: product.servings)
  }
  public func validate() throws {
    guard product.id == "personal:" + id.uuidString.lowercased() else {
      throw NutritionError.invalidEntry
    }
    try product.validate()
  }
}

/// Independent recipe; deleting or editing it does not rewrite recorded meals.
public struct FoodRecipe: Codable, Equatable, Identifiable, Sendable {
  public var id: UUID
  public var name: String
  public var ingredients: [FoodPortion]
  public var yieldGrams: Double
  public var servingCount: Int?
  public var note: String
  public init(
    id: UUID = UUID(), name: String = "", ingredients: [FoodPortion] = [], yieldGrams: Double = 0,
    servingCount: Int? = nil, note: String = ""
  ) {
    self.id = id
    self.name = name
    self.ingredients = ingredients
    self.yieldGrams = yieldGrams
    self.servingCount = servingCount
    self.note = note
  }
  public var total: Nutrients { ingredients.reduce(Nutrients()) { $0 + $1.nutrients } }
  public func product() throws -> FoodProduct {
    guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, name.count <= 300,
      note.count <= 2000, (1...100).contains(ingredients.count),
      Set(ingredients.map(\.id)).count == ingredients.count,
      yieldGrams.isFinite, yieldGrams > 0, yieldGrams <= 100_000,
      servingCount == nil || (1...1000).contains(servingCount ?? 0)
    else { throw NutritionError.invalidRecipe }
    for ingredient in ingredients { try ingredient.validate() }
    let serving = servingCount.flatMap { count -> [FoodServing]? in
      guard count > 0 else { return nil }
      return [FoodServing(kind: .serving, amount: yieldGrams / Double(count))]
    }
    let product = FoodProduct(
      id: "recipe:" + id.uuidString.lowercased(), name: name,
      per100Units: total.scaled(by: 100 / yieldGrams), servings: serving)
    try product.validate()
    return product
  }
  public func validate() throws {
    _ = try product()
  }
}
