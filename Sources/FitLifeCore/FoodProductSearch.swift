import Foundation

/// Searches personal snapshots using the same words, prefixes and barcode rules as the catalog.
public enum FoodProductSearch {
  public static func search(_ query: String, products: [FoodProduct], limit: Int = 40) throws
    -> [FoodProduct]
  {
    let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard (2...100).contains(query.count), (1...100).contains(limit) else {
      throw FoodCatalogError.invalidQuery
    }
    let isBarcode = query.allSatisfy { $0.isASCII && $0.isNumber }
    if isBarcode, FoodBarcode.normalized(query) == nil { throw FoodCatalogError.invalidQuery }
    let normalized = FoodCatalog.normalized(query)
    let terms = normalized.split(separator: " ").map(String.init)
    guard !terms.isEmpty else { throw FoodCatalogError.invalidQuery }
    var seen = Set<String>()
    var matches: [(rank: Int, name: String, product: FoodProduct)] = []
    for (offset, product) in products.enumerated() {
      if offset.isMultiple(of: 128) { try Task.checkCancellation() }
      guard seen.insert(product.id).inserted else { continue }
      let name = FoodCatalog.normalized(product.name)
      if isBarcode {
        guard barcode(product) == query else { continue }
      } else {
        let words = (name + " " + FoodCatalog.normalized(product.brand)).split(separator: " ")
        guard terms.allSatisfy({ term in words.contains { $0.hasPrefix(term) } }) else { continue }
      }
      let rank = name == normalized ? 0 : name.hasPrefix(normalized) ? 1 : 2
      matches.append((rank, name, product))
    }
    return matches.sorted {
      if $0.rank != $1.rank { return $0.rank < $1.rank }
      if $0.name != $1.name { return $0.name < $1.name }
      return $0.product.id < $1.product.id
    }.prefix(limit).map(\.product)
  }

  /// Personal corrections win over catalog cards for the same barcode; distinct foods stay separate.
  public static func merging(personal: [FoodProduct], catalog: [FoodProduct], limit: Int = 40)
    -> [FoodProduct]
  {
    var seen = Set<String>()
    let codes = Set(personal.compactMap(barcode))
    return (personal + catalog.filter { barcode($0).map { !codes.contains($0) } ?? true })
      .filter { seen.insert($0.id).inserted }.prefix(max(0, limit)).map { $0 }
  }

  private static func barcode(_ product: FoodProduct) -> String? {
    let legacy = product.id.hasPrefix("off:") ? String(product.id.dropFirst(4)) : product.id
    return FoodBarcode.normalized(product.barcode ?? legacy)
  }
}
