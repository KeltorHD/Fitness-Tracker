import Foundation
import Testing

@testable import FitLifeCore

private let heartReportStart = Date(timeIntervalSince1970: 1_700_000_000)

private func heartWorkout(_ offset: Double, exercise: Exercise, bpm: [Double]) throws
  -> (Workout, HeartRateRecording)
{
  let start = heartReportStart.addingTimeInterval(offset)
  let row = WorkoutExercise(exercise: exercise, sets: [WorkoutSet(completedAt: start)])
  var workout = Workout(name: "Тест", startedAt: start, exercises: [row])
  workout.endedAt = start.addingTimeInterval(100)
  workout.status = .completed
  return (
    workout,
    try HeartRateRecording(
      workoutID: workout.id, mode: .bluetooth,
      readings: bpm.enumerated().map { index, value in
        HeartRateReading(
          date: start.addingTimeInterval(Double(index * 5)), beatsPerMinute: value,
          workoutExerciseID: row.id)
      })
  )
}

@Test func heartRateBaselineUsesEarlierMatchingSessionsWithEqualSessionWeights() throws {
  let exercise = Exercise(name: "Жим", muscle: .chest)
  let (current, recording) = try heartWorkout(1000, exercise: exercise, bpm: [120, 140])
  let (first, firstRecord) = try heartWorkout(0, exercise: exercise, bpm: [90, 90, 90])
  let (second, secondRecord) = try heartWorkout(200, exercise: exercise, bpm: [110])
  let (future, futureRecord) = try heartWorkout(2000, exercise: exercise, bpm: [200])
  let (other, otherRecord) = try heartWorkout(
    400,
    exercise: Exercise(name: "Тяга", muscle: .back), bpm: [180])
  let report = WorkoutHeartRateReport(
    workout: current, recording: recording,
    history: [current, first, second, future, other],
    recordings: Dictionary(
      uniqueKeysWithValues: [recording, firstRecord, secondRecord, futureRecord, otherRecord]
        .map { ($0.workoutID, $0) }))
  #expect(report.average == 130 && report.maximum == 140)
  #expect(report.usualAverage == 100 && report.comparisonCount == 2)
}

@Test func exerciseHeartRateUsesRowIdentityAndLinkedHistoryWithoutAssigningOldSamples() throws {
  let exercise = Exercise(name: "Жим", muscle: .chest)
  let (current, recording) = try heartWorkout(1000, exercise: exercise, bpm: [120])
  let historicalExercise = Exercise(name: "Импорт", muscle: .chest)
  let (previous, previousRecord) = try heartWorkout(0, exercise: historicalExercise, bpm: [100])
  let unassigned = HeartRateReading(
    date: current.startedAt.addingTimeInterval(10), beatsPerMinute: 200)
  let mixed = try HeartRateRecording(
    workoutID: current.id, mode: .bluetooth,
    readings: recording.readings + [unassigned])
  let report = WorkoutHeartRateReport(
    workout: current, exerciseRowID: current.exercises[0].id,
    recording: mixed, history: [previous], recordings: [previous.id: previousRecord],
    links: [ExerciseLink(id: historicalExercise.id, catalogID: exercise.id)])
  #expect(report.average == 120 && report.usualAverage == 100)
  #expect(report.readings.count == 1)
  let noHistory = WorkoutHeartRateReport(workout: current, exerciseRowID: UUID(), recording: mixed)
  #expect(noHistory.average == nil && noHistory.usualAverage == nil)
}

@Test func heartRateReportExcludesPausesOutsideBoundsAndWrongWorkout() throws {
  let exercise = Exercise(name: "Жим", muscle: .chest)
  var (workout, _) = try heartWorkout(0, exercise: exercise, bpm: [])
  workout.pauses = [
    WorkoutPause(
      startedAt: heartReportStart.addingTimeInterval(10),
      endedAt: heartReportStart.addingTimeInterval(20))
  ]
  let record = try HeartRateRecording(
    workoutID: workout.id, mode: .bluetooth,
    readings: [-5.0, 0, 15, 25, 105].map {
      HeartRateReading(
        date: heartReportStart.addingTimeInterval($0), beatsPerMinute: $0 == 15 ? 200 : 100)
    })
  let report = WorkoutHeartRateReport(workout: workout, recording: record)
  #expect(report.readings.count == 2 && report.average == 100)
  let wrong = try HeartRateRecording(workoutID: UUID(), mode: .bluetooth, readings: record.readings)
  #expect(WorkoutHeartRateReport(workout: workout, recording: wrong).readings.isEmpty)
}

@Test func heartRateExerciseAssociationRoundTripsAndOldReadingsStayUnassigned() throws {
  let old = Data("{\"date\":0,\"beatsPerMinute\":90}".utf8)
  let decoded = try JSONDecoder().decode(HeartRateReading.self, from: old)
  #expect(decoded.workoutExerciseID == nil && decoded.isValid)
  let assigned = HeartRateReading(
    date: heartReportStart, beatsPerMinute: 100, workoutExerciseID: UUID())
  #expect(
    try JSONDecoder().decode(HeartRateReading.self, from: JSONEncoder().encode(assigned))
      == assigned)
  let empty = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
  #expect(
    !HeartRateReading(date: heartReportStart, beatsPerMinute: 100, workoutExerciseID: empty).isValid
  )
}

@Test func recentExercisesUseLastPerformedStageAndDeduplicateLinks() {
  let first = Exercise(name: "Жим", muscle: .chest)
  let second = Exercise(name: "Тяга", muscle: .back)
  let imported = Exercise(name: "Импорт жима", muscle: .chest)
  let completed = WorkoutSet(completedAt: heartReportStart)
  let recent = WorkoutSet(completedAt: heartReportStart.addingTimeInterval(30))
  let drop = WorkoutSet(
    completedAt: heartReportStart.addingTimeInterval(10),
    dropStages: [
      DropSetStage(
        repetitions: 5, weightKG: 5, completedAt: heartReportStart.addingTimeInterval(40))
    ])
  let workouts = [
    Workout(
      name: "История", startedAt: heartReportStart,
      exercises: [
        WorkoutExercise(exercise: first, sets: [completed]),
        WorkoutExercise(exercise: second, sets: [drop]),
        WorkoutExercise(exercise: imported, sets: [recent]),
        WorkoutExercise(
          exercise: Exercise(name: "Не выполнено", muscle: .arms), sets: [WorkoutSet()]),
      ])
  ]
  let result = RecentExercises.list(
    workouts: workouts,
    links: [ExerciseLink(id: imported.id, catalogID: first.id)])
  #expect(result.map(\.id) == [second.id, imported.id])
  var cancelled = workouts[0]
  cancelled.status = .cancelled
  #expect(RecentExercises.list(workouts: [cancelled]).isEmpty)
}
