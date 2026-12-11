import Foundation

public enum FoodCatalogError: Error, Sendable {
  case invalidData, invalidQuery
}

/// A versioned, immutable reference catalog; saved portions keep their own product snapshots.
public struct FoodCatalog: Sendable {
  public struct Record: Codable, Sendable {
    public let product: FoodProduct
    public let nameEN: String
    public let aliases: [String]
  }

  private struct Payload: Decodable {
    let schemaVersion: Int
    let version: String
    let records: [Record]
  }

  private struct IndexedRecord: Sendable {
    let record: Record
    let names: [String]
    let words: [String]
  }

  public let version: String
  public var count: Int { records.count }
  private let records: [IndexedRecord]
  private let barcodes: [String: Int]

  public init(data: Data) throws {
    guard data.count <= 30_000_000 else { throw FoodCatalogError.invalidData }
    let payload: Payload
    do { payload = try JSONDecoder().decode(Payload.self, from: data) } catch {
      throw FoodCatalogError.invalidData
    }
    guard payload.schemaVersion == 1, !payload.version.isEmpty,
      (1...50_000).contains(payload.records.count)
    else { throw FoodCatalogError.invalidData }
    var seen = Set<String>()
    var index: [String: Int] = [:]
    var indexed: [IndexedRecord] = []
    for (offset, record) in payload.records.enumerated() {
      if offset.isMultiple(of: 128) { try Task.checkCancellation() }
      let product = record.product
      guard (try? product.validate()) != nil, seen.insert(product.id).inserted,
        product.imageURL == nil, !record.nameEN.isEmpty, record.nameEN.count <= 500,
        record.aliases.count <= 20, record.aliases.allSatisfy({ !$0.isEmpty && $0.count <= 300 }),
        let url = product.sourceURL, url.scheme == "https", url.user == nil, url.password == nil,
        (product.id.hasPrefix("usda:") && url.host == "fdc.nal.usda.gov")
          || (product.id.hasPrefix("off:") && url.host == "world.openfoodfacts.org")
      else { throw FoodCatalogError.invalidData }
      if let code = product.barcode {
        guard FoodBarcode.normalized(code) == code, index[code] == nil else {
          throw FoodCatalogError.invalidData
        }
        index[code] = offset
      }
      let names = ([product.name, record.nameEN] + record.aliases).map(Self.normalized)
      let words = (names + [Self.normalized(product.brand)]).flatMap {
        $0.split(separator: " ").map(String.init)
      }
      indexed.append(IndexedRecord(record: record, names: names, words: words))
    }
    version = payload.version
    records = indexed
    barcodes = index
  }

  public func search(_ query: String, preferRussian: Bool = true, limit: Int = 40) throws
    -> [FoodProduct]
  {
    try Task.checkCancellation()
    let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard (2...100).contains(query.count), (1...100).contains(limit) else {
      throw FoodCatalogError.invalidQuery
    }
    func product(_ record: Record) -> FoodProduct {
      var value = record.product
      if !preferRussian { value.name = record.nameEN }
      return value
    }
    if query.allSatisfy({ $0.isASCII && $0.isNumber }) {
      guard FoodBarcode.normalized(query) != nil else { throw FoodCatalogError.invalidQuery }
      return barcodes[query].map { [product(records[$0].record)] } ?? []
    }
    let normalized = Self.normalized(query)
    let terms = normalized.split(separator: " ").map(String.init)
    guard !terms.isEmpty else { throw FoodCatalogError.invalidQuery }
    var matches: [(score: Int, name: String, record: Record)] = []
    for (offset, item) in records.enumerated() {
      if offset.isMultiple(of: 128) { try Task.checkCancellation() }
      guard terms.allSatisfy({ term in item.words.contains { $0.hasPrefix(term) } }) else {
        continue
      }
      let rank =
        item.names.contains(normalized)
        ? 0 : item.names.contains { $0.hasPrefix(normalized) } ? 1 : 2
      let score = rank * 2 + (item.record.product.id.hasPrefix("usda:") ? 0 : 1)
      matches.append((score, item.names[0], item.record))
    }
    return matches.sorted {
      if $0.score != $1.score { return $0.score < $1.score }
      if $0.name != $1.name { return $0.name < $1.name }
      return $0.record.product.id < $1.record.product.id
    }.prefix(limit).map { product($0.record) }
  }

  private static func normalized(_ value: String) -> String {
    value.folding(
      options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "ru_RU")
    )
    .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
    .joined(separator: " ")
  }
}
