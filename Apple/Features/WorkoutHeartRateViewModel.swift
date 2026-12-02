import FitLifeCore
import Foundation
import Observation

@MainActor @Observable final class WorkoutHeartRateViewModel {
  private(set) var recording: HeartRateRecording?
  private(set) var points: [HeartRateChartPoint] = []
  private(set) var loading = false
  private(set) var error: String?
  private(set) var report: WorkoutHeartRateReport?
  @ObservationIgnored private let tracker: TrackerViewModel
  @ObservationIgnored private var requestID: UUID?
  init(tracker: TrackerViewModel) { self.tracker = tracker }

  func load(
    _ workout: Workout, importHealth: Bool, exerciseRowID: UUID? = nil,
    history: [Workout] = [], links: [ExerciseLink] = []
  ) async {
    let id = UUID()
    requestID = id
    loading = true
    error = nil
    recording = nil
    points = []
    report = nil
    defer { if requestID == id { loading = false } }
    do {
      let value: HeartRateRecording?
      if importHealth {
        value = try await tracker.importHeartRate(for: workout)
      } else {
        value = try await tracker.recording(for: workout.id)
      }
      try Task.checkCancellation()
      guard requestID == id else { return }
      var recordings: [UUID: HeartRateRecording] = [:]
      for previous in WorkoutHeartRateReport.comparisonWorkouts(
        for: workout,
        exerciseRowID: exerciseRowID, history: history, links: links)
      {
        try Task.checkCancellation()
        if let stored = try await tracker.recording(for: previous.id) {
          recordings[previous.id] = stored
        }
      }
      try Task.checkCancellation()
      guard requestID == id else { return }
      let summary = WorkoutHeartRateReport(
        workout: workout, exerciseRowID: exerciseRowID, recording: value,
        history: history, recordings: recordings, links: links)
      let readings = summary.readings
      report = summary
      recording = try value.map {
        try HeartRateRecording(
          workoutID: $0.workoutID, mode: $0.mode, readings: readings, origin: $0.origin)
      }
      points = HeartRateChartPoint.make(readings: readings, pauses: workout.pauses)
    } catch {
      guard !Task.isCancelled, requestID == id else { return }
      self.error = tracker.message(
        for: error, operation: "workoutHeartRate",
        fallback: "Не удалось загрузить пульс. Проверьте доступ и попробуйте ещё раз.")
    }
  }
}
