import Foundation
import Testing

@testable import FitLifeCore

@Test func personalFoodSearchMatchesWordsBrandAndRussianSpellingWithoutSubstringNoise() throws {
  let food = FoodProduct(id: "a", name: "Творог лёгкий", brand: "Ферма", per100Units: Nutrients())
  let other = FoodProduct(id: "b", name: "Творожок", per100Units: Nutrients())
  #expect(try FoodProductSearch.search(" ЛЕГК фер ", products: [other, food]) == [food])
  #expect(try FoodProductSearch.search("ворог", products: [food]).isEmpty)
  #expect(try FoodProductSearch.search("твор", products: [other, food]).count == 2)
}

@Test func personalFoodSearchUsesExactBarcodesAndPrefersPersonalCorrectionsWhenMerging() throws {
  let catalog = FoodProduct(
    id: "off:01234567", name: "Молоко", per100Units: Nutrients(calories: 50))
  var source = catalog
  source.barcode = "01234567"
  let personal = SavedFoodProduct(product: source).product
  #expect(try FoodProductSearch.search("01234567", products: [personal]) == [personal])
  #expect(try FoodProductSearch.search("11234567", products: [personal]).isEmpty)
}

@Test func unifiedFoodResultsKeepDistinctProductsWhileDeduplicatingIdsAndCorrectedBarcodes() {
  let original = FoodProduct(id: "off:01234567", name: "Молоко", per100Units: Nutrients())
  let corrected = SavedFoodProduct(product: original).product
  let recipe = FoodProduct(id: "recipe:abc", name: "Молочная каша", per100Units: Nutrients())
  let different = FoodProduct(id: "usda:abc", name: "Молоко", per100Units: Nutrients())
  #expect(
    FoodProductSearch.merging(
      personal: [corrected, recipe, corrected], catalog: [original, different])
      == [corrected, recipe, different])
  #expect(FoodProductSearch.merging(personal: [recipe], catalog: [different], limit: 1) == [recipe])
}

@Test func personalFoodSearchRanksExactNamesBeforePrefixesAndRejectsInvalidInput() throws {
  let exact = FoodProduct(id: "a", name: "Каша", per100Units: Nutrients())
  let prefix = FoodProduct(id: "b", name: "Каша с молоком", per100Units: Nutrients())
  #expect(
    try FoodProductSearch.search("каша", products: [prefix, exact, exact]) == [exact, prefix])
  for query in ["", "а", "1234567", "💪💪", String(repeating: "x", count: 101)] {
    #expect(throws: FoodCatalogError.self) {
      try FoodProductSearch.search(query, products: [exact])
    }
  }
}
