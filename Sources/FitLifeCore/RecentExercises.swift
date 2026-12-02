import Foundation

/// Derives recency from performed sets in the synchronized journal, without a second local history.
public enum RecentExercises {
  public static func list(workouts: [Workout], links: [ExerciseLink] = []) -> [Exercise] {
    var latest: [UUID: (exercise: Exercise, date: Date)] = [:]
    for workout in workouts where workout.status != .cancelled {
      for row in workout.exercises {
        guard let date = row.sets.flatMap(\.performedStages).compactMap(\.completedAt).max() else {
          continue
        }
        let id = PersonalExercises.catalogID(for: row.exercise.id, links: links)
        if latest[id].map({ $0.date >= date }) == true { continue }
        latest[id] = (ExerciseLibrary.entry(for: id)?.exercise ?? row.exercise, date)
      }
    }
    return latest.values.sorted {
      $0.date == $1.date
        ? $0.exercise.id.uuidString < $1.exercise.id.uuidString : $0.date > $1.date
    }.map(\.exercise)
  }
}
