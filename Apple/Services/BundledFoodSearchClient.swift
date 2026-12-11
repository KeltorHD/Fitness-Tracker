import FitLifeCore
import Foundation

/// The immutable reference file is shipped only in the main iOS target.
actor BundledFoodSearchClient: FoodSearching {
  private let url: URL?
  private var catalog: FoodCatalog?

  init(
    url: URL? = Bundle.main.url(
      forResource: "catalog", withExtension: "json", subdirectory: "FoodCatalog")
  ) {
    self.url = url
  }

  func search(_ query: String, preferRussian: Bool) async throws -> [FoodProduct] {
    try Task.checkCancellation()
    if catalog == nil {
      guard let url else { throw FoodSearchError.catalogUnavailable }
      do { catalog = try FoodCatalog(data: Data(contentsOf: url)) } catch is CancellationError {
        throw CancellationError()
      } catch { throw FoodSearchError.catalogUnavailable }
    }
    guard let catalog else { throw FoodSearchError.catalogUnavailable }
    do { return try catalog.search(query, preferRussian: preferRussian) } catch FoodCatalogError
      .invalidQuery
    {
      throw FoodSearchError.invalidQuery
    }
  }
}
