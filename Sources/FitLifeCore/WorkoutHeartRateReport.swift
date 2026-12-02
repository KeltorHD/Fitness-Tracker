import Foundation

/// Compares measured samples with earlier sessions. This is a personal baseline, not a medical range.
public struct WorkoutHeartRateReport: Equatable, Sendable {
  public let readings: [HeartRateReading]
  public let average: Double?
  public let maximum: Double?
  public let usualAverage: Double?
  public let comparisonCount: Int

  /// Select before reading sidecar files: unrelated sessions cannot contribute to this baseline.
  public static func comparisonWorkouts(
    for workout: Workout, exerciseRowID: UUID? = nil, history: [Workout], links: [ExerciseLink] = []
  ) -> [Workout] {
    func identity(_ row: WorkoutExercise) -> UUID {
      PersonalExercises.catalogID(for: row.exercise.id, links: links)
    }
    let target = exerciseRowID.flatMap { id in workout.exercises.first { $0.id == id } }
    let signature = workout.exercises.map(identity).sorted { $0.uuidString < $1.uuidString }
    return history.filter { previous in
      guard previous.id != workout.id, previous.status == .completed,
        previous.startedAt < workout.startedAt
      else { return false }
      if let target { return previous.exercises.contains { identity($0) == identity(target) } }
      return exerciseRowID == nil && !signature.isEmpty
        && previous.exercises.map(identity).sorted { $0.uuidString < $1.uuidString } == signature
    }
  }

  public init(
    workout: Workout, exerciseRowID: UUID? = nil, recording: HeartRateRecording?,
    history: [Workout] = [], recordings: [UUID: HeartRateRecording] = [:],
    links: [ExerciseLink] = [], now: Date = Date()
  ) {
    func samples(_ record: HeartRateRecording?, in session: Workout, rows: Set<UUID>?)
      -> [HeartRateReading]
    {
      guard record?.workoutID == session.id else { return [] }
      return (record?.readings ?? []).filter { reading in
        reading.isValid && reading.date >= session.startedAt
          && reading.date <= (session.endedAt ?? now)
          && !session.pauses.contains { ($0.startedAt...$0.endedAt).contains(reading.date) }
          && (session.pausedAt.map { reading.date < $0 } ?? true)
          && (rows.map { allowed in reading.workoutExerciseID.map(allowed.contains) ?? false }
            ?? true)
      }
    }
    func mean(_ values: [HeartRateReading]) -> Double? {
      values.isEmpty ? nil : values.reduce(0) { $0 + $1.beatsPerMinute } / Double(values.count)
    }
    func identity(_ row: WorkoutExercise) -> UUID {
      PersonalExercises.catalogID(for: row.exercise.id, links: links)
    }
    let target = exerciseRowID.flatMap { id in workout.exercises.first { $0.id == id } }
    let rows = exerciseRowID.map { Set([$0]) }
    readings = samples(recording, in: workout, rows: rows)
    average = mean(readings)
    maximum = readings.map(\.beatsPerMinute).max()
    var averages: [Double] = []
    for previous in Self.comparisonWorkouts(
      for: workout, exerciseRowID: exerciseRowID,
      history: history, links: links)
    {
      let matchingRows: Set<UUID>?
      if let target {
        matchingRows = Set(previous.exercises.filter { identity($0) == identity(target) }.map(\.id))
      } else {
        matchingRows = nil
      }
      if let value = mean(samples(recordings[previous.id], in: previous, rows: matchingRows)) {
        averages.append(value)
      }
    }
    comparisonCount = averages.count
    usualAverage = averages.isEmpty ? nil : averages.reduce(0, +) / Double(averages.count)
  }
}
