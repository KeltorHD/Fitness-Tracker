import Foundation

extension NutritionSnapshot {
  func validateArchive() throws {
    guard entries.count <= 10_000, water.count <= 50_000, supplements.count <= 50_000,
      plans.count <= 1000, products.count <= 10_000, recipes.count <= 1000
    else { throw WorkoutArchiveError.tooManyNutritionRecords }
    let values = values
    guard Set(values.map(\.key)).count == values.count else {
      throw WorkoutArchiveError.duplicateID
    }
    for value in values { try value.validate() }
    // Reject oversized photo archives before allocating a large base64 JSON buffer.
    var photoBytes = 0
    for entry in entries {
      if let photo = entry.photo { photoBytes += ((photo.count + 2) / 3) * 4 }
      guard photoBytes <= WorkoutArchiveCodec.maximumBytes else {
        throw WorkoutArchiveError.tooLarge
      }
    }
  }
}

public struct NutritionArchiveImportSummary: Equatable, Sendable {
  public let addedEntries: Int
  public let addedWater: Int
  public let addedSupplements: Int
  public let addedPlans: Int
  public let addedProducts: Int
  public let addedRecipes: Int
  public let addedFavorites: Int
  public let addedGoal: Bool
  public let skippedExisting: Int
  public var addedRecords: Int {
    addedEntries + addedWater + addedSupplements + addedPlans + addedProducts + addedRecipes
      + addedFavorites + (addedGoal ? 1 : 0)
  }
}

/// Adds missing records and favorites; preserves existing versions and the current goal.
public struct NutritionArchiveImportPlan: Sendable {
  public let additions: NutritionSnapshot
  public let summary: NutritionArchiveImportSummary

  public init(
    snapshot: NutritionSnapshot = NutritionSnapshot(),
    existing: NutritionSnapshot = NutritionSnapshot()
  ) throws {
    try snapshot.validateArchive()
    let existingKeys = Set(existing.values.map(\.key))
    let entries = snapshot.entries.filter {
      !existingKeys.contains(TrainingRecordKey(kind: .foodEntry, id: $0.id))
    }
    let water = snapshot.water.filter {
      !existingKeys.contains(TrainingRecordKey(kind: .waterEntry, id: $0.id))
    }
    let supplements = snapshot.supplements.filter {
      !existingKeys.contains(TrainingRecordKey(kind: .supplementEntry, id: $0.id))
    }
    let plans = snapshot.plans.filter {
      !existingKeys.contains(TrainingRecordKey(kind: .supplementPlan, id: $0.id))
    }
    let products = snapshot.products.filter {
      !existingKeys.contains(TrainingRecordKey(kind: .savedFoodProduct, id: $0.id))
    }
    let recipes = snapshot.recipes.filter {
      !existingKeys.contains(TrainingRecordKey(kind: .foodRecipe, id: $0.id))
    }
    let favoriteIDs = Set((existing.profile?.favorites ?? []).map(\.id))
    let favorites = (snapshot.profile?.favorites ?? []).filter { !favoriteIDs.contains($0.id) }
    guard (existing.profile?.favorites.count ?? 0) + favorites.count <= 500 else {
      throw WorkoutArchiveError.tooManyNutritionRecords
    }
    let addedGoal = snapshot.profile?.goal != nil && existing.profile?.goal == nil
    var profile: NutritionProfile?
    if addedGoal || !favorites.isEmpty {
      profile = NutritionProfile(
        goal: existing.profile?.goal ?? snapshot.profile?.goal,
        favorites: (existing.profile?.favorites ?? []) + favorites)
      try profile?.validate()
    }
    additions = NutritionSnapshot(
      entries: entries, water: water, supplements: supplements, plans: plans,
      profile: profile, products: products, recipes: recipes)
    var skipped = snapshot.entries.count - entries.count
    skipped += snapshot.water.count - water.count
    skipped += snapshot.supplements.count - supplements.count
    skipped += snapshot.plans.count - plans.count
    skipped += snapshot.products.count - products.count
    skipped += snapshot.recipes.count - recipes.count
    skipped += (snapshot.profile?.favorites.count ?? 0) - favorites.count
    skipped += snapshot.profile?.goal != nil && !addedGoal ? 1 : 0
    summary = NutritionArchiveImportSummary(
      addedEntries: entries.count, addedWater: water.count,
      addedSupplements: supplements.count, addedPlans: plans.count, addedProducts: products.count,
      addedRecipes: recipes.count, addedFavorites: favorites.count, addedGoal: addedGoal,
      skippedExisting: skipped)
  }
}
