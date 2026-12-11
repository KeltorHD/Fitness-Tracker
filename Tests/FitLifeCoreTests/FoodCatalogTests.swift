import Foundation
import Testing

@testable import FitLifeCore

private func catalogData() throws -> Data {
  let apple = FoodProduct(
    id: "usda:1", name: "Яблоко свежее",
    per100Units: Nutrients(calories: 52, protein: 0.3, fat: 0.2, carbohydrates: 14),
    sourceURL: URL(string: "https://fdc.nal.usda.gov/food-details/1/nutrients"))
  let honey = FoodProduct(
    id: "off:0123456789012", name: "Мёд цветочный", brand: "Пасека",
    per100Units: Nutrients(calories: 320, carbohydrates: 80),
    sourceURL: URL(string: "https://world.openfoodfacts.org/product/0123456789012"),
    barcode: "0123456789012")
  let records = [
    FoodCatalog.Record(product: apple, nameEN: "Apple, raw", aliases: ["яблоки"]),
    FoodCatalog.Record(product: honey, nameEN: "Flower honey", aliases: ["цветочный мёд"]),
  ]
  struct Payload: Encodable {
    let schemaVersion = 1
    let version = "test"
    let records: [FoodCatalog.Record]
  }
  return try JSONEncoder().encode(Payload(records: records))
}

@Test func foodCatalogSearchUsesRussianEnglishAliasesAndWordPrefixes() throws {
  let catalog = try FoodCatalog(data: catalogData())
  #expect(catalog.count == 2 && catalog.version == "test")
  for query in ["МЕД", "цветоч мед", "Пасека", "honey"] {
    #expect(try catalog.search(query).map(\.id) == ["off:0123456789012"])
  }
  #expect(try catalog.search("яблоки").first?.name == "Яблоко свежее")
  #expect(try catalog.search("raw apple", preferRussian: false).first?.name == "Apple, raw")
  #expect(try catalog.search("apple").first?.name == "Яблоко свежее")
  #expect(try catalog.search("нет такого продукта").isEmpty)
  #expect(try catalog.search("мёд", limit: 1).count == 1)
}

@Test func foodCatalogBarcodesAreExactAndPreserveLeadingZeros() throws {
  let catalog = try FoodCatalog(data: catalogData())
  #expect(try catalog.search(" 0123456789012 ").first?.barcode == "0123456789012")
  #expect(try catalog.search("123456789012").isEmpty)
  for query in ["", "а", "123", "---", String(repeating: "а", count: 101)] {
    #expect(throws: FoodCatalogError.self) { try catalog.search(query) }
  }
  #expect(throws: FoodCatalogError.self) { try catalog.search("apple", limit: 0) }
}

@Test func foodCatalogRejectsCorruptDuplicateAndUnsupportedResources() throws {
  let data = try catalogData()
  let original = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
  var unsupported = original
  unsupported["schemaVersion"] = 2
  var duplicate = original
  let records = try #require(original["records"] as? [[String: Any]])
  duplicate["records"] = records + records
  var invalid = original
  var badRecords = records
  var product = try #require(badRecords[0]["product"] as? [String: Any])
  product["sourceURL"] = "https://other.example/product"
  badRecords[0]["product"] = product
  invalid["records"] = badRecords
  for value in [unsupported, duplicate, invalid] {
    #expect(throws: FoodCatalogError.self) {
      try FoodCatalog(data: JSONSerialization.data(withJSONObject: value))
    }
  }
  #expect(throws: FoodCatalogError.self) { try FoodCatalog(data: Data("broken".utf8)) }
}

@Test func bundledFoodCatalogContainsRealProductsAndPreservesSavedNutrition() throws {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
  let catalog = try FoodCatalog(
    data: Data(contentsOf: root.appendingPathComponent("Resources/FoodCatalog/catalog.json")))
  #expect(catalog.count > 200)
  let dry = try #require(try catalog.search("гречневая крупа сухая").first)
  let cooked = try #require(try catalog.search("гречневая каша").first)
  #expect(dry.id == "usda:170685" && cooked.id == "usda:170686")
  #expect(dry.per100Units.calories > cooked.per100Units.calories)
  let entry = FoodEntry(
    date: Date(timeIntervalSince1970: 1_700_000_000.125), title: "Гречка",
    portions: [FoodPortion(product: cooked, amount: 150)])
  let value = TrainingValue.foodEntry(entry)
  try value.validate()
  let roundTrip = try TrainingCoding.decoder().decode(
    TrainingValue.self, from: TrainingCoding.encoder().encode(value))
  #expect(roundTrip == value)
  #expect(try catalog.search("молоко").contains { $0.id.hasPrefix("off:") })
}
