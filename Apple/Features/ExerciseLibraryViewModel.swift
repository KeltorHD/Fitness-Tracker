import FitLifeCore
import Foundation
import Observation

@MainActor @Observable final class ExerciseLibraryViewModel {
  var search = "" { didSet { refresh() } }
  var muscleSelection: ExerciseMuscleSelection { didSet { refresh() } }
  var groups: Set<MuscleGroup> {
    get { muscleSelection.groups }
    set {
      muscleSelection = ExerciseMuscleSelection(
        groups: newValue, muscles: muscleSelection.muscles, regions: muscleSelection.regions)
    }
  }
  var equipment: Set<ExerciseEquipment> = [] { didSet { refresh() } }
  var language: AppLanguage = .russian { didSet { refresh() } }
  private(set) var results: [ExerciseLibraryEntry]
  private(set) var recentExercises: [Exercise] = []
  private(set) var catalogResults: [ExerciseLibraryEntry] = []
  @ObservationIgnored private var recentSource: [Exercise] = []
  private(set) var loadingError = ExerciseLibrary.loadingError
  @ObservationIgnored private let find:
    (String, ExerciseMuscleSelection, Set<ExerciseEquipment>, AppLanguage) -> [ExerciseLibraryEntry]

  init(
    groups: Set<MuscleGroup> = [], muscles: Set<ExerciseMuscle> = [],
    regions: Set<ExerciseMuscleRegion> = [],
    find:
      @escaping (String, ExerciseMuscleSelection, Set<ExerciseEquipment>, AppLanguage) ->
      [ExerciseLibraryEntry] =
      {
        ExerciseLibrary.search($0, muscleSelection: $1, equipment: $2, language: $3)
      }
  ) {
    self.find = find
    let selection = ExerciseMuscleSelection(groups: groups, muscles: muscles, regions: regions)
    muscleSelection = selection
    results = find("", selection, [], .russian)
    catalogResults = results
  }
  func updateHistory(_ workouts: [Workout], links: [ExerciseLink]) {
    recentSource = RecentExercises.list(workouts: workouts, links: links)
    refresh()
  }
  func reset() {
    search = ""
    muscleSelection = ExerciseMuscleSelection()
    equipment = []
  }
  private func refresh() {
    do {
      _ = try ExerciseLibrary.document(language: language)
      loadingError = nil
      results = find(search, muscleSelection, equipment, language)
      let entries = Dictionary(uniqueKeysWithValues: results.map { ($0.id, $0) })
      recentExercises = recentSource.compactMap { exercise in
        if let entry = entries[exercise.id] { return entry.exercise }
        guard ExerciseLibrary.entry(for: exercise.id) == nil, equipment.isEmpty,
          muscleSelection.isEmpty || muscleSelection.groups.contains(exercise.muscle),
          search.isEmpty || exercise.name.localizedStandardContains(search)
        else { return nil }
        return exercise
      }
      let recentIDs = Set(recentExercises.map(\.id))
      catalogResults = results.filter { !recentIDs.contains($0.id) }
    } catch {
      loadingError = error.localizedDescription
      results = []
      recentExercises = []
      catalogResults = []
    }
  }
}
