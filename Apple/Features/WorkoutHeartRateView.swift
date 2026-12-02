import FitLifeCore
import SwiftUI

struct WorkoutHeartRateView: View {
  @Environment(AppStore.self) private var store
  @Environment(\.locale) private var locale
  let workout: Workout
  @State private var model: WorkoutHeartRateViewModel
  @State private var request = 0
  @State private var importHealth = false
  @State private var exerciseRowID: UUID?
  init(workout: Workout, tracker: TrackerViewModel) {
    self.workout = workout
    _model = State(initialValue: WorkoutHeartRateViewModel(tracker: tracker))
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Label(L10n.text("Пульс", locale: locale), systemImage: "heart.fill").font(.headline)
      Picker(L10n.text("Упражнение", locale: locale), selection: $exerciseRowID) {
        Text(L10n.text("Вся тренировка", locale: locale)).tag(nil as UUID?)
        ForEach(workout.exercises) { row in
          Text(L10n.exerciseName(row.exercise, locale: locale)).tag(Optional(row.id))
        }
      }.accessibilityIdentifier("workoutHeartRateExercise")
      if model.loading { ProgressView() }
      if let record = model.recording, !model.points.isEmpty {
        HStack {
          if let average = record.average {
            Text(
              L10n.format(
                "Средний: %@", average.formatted(.number.precision(.fractionLength(0))),
                locale: locale))
          }
          Spacer()
          if let maximum = record.maximum {
            Text(
              L10n.format(
                "Максимум: %@", maximum.formatted(.number.precision(.fractionLength(0))),
                locale: locale))
          }
        }.font(.subheadline)
        HeartRateLineChart(points: model.points).frame(height: 210).accessibilityLabel(
          L10n.text("Пульс во время тренировки", locale: locale))
        Text(
          L10n.text(
            record.origin == .miFitnessCloud
              ? "Источник: Mi Fitness"
              : record.origin == .liveHealthKit
                ? "Источник: пульс во время тренировки"
                : record.mode == .bluetooth
                  ? "Источник: Bluetooth-пульсометр" : "Источник: Apple «Здоровье»", locale: locale)
        )
        .font(.caption).foregroundStyle(.secondary)
      } else if !model.loading {
        Text(L10n.text("Нет записанных измерений пульса.", locale: locale)).foregroundStyle(
          .secondary)
      }
      if let report = model.report, !report.readings.isEmpty {
        if let usual = report.usualAverage {
          Text(
            L10n.format(
              "Обычно по вашей истории: %@ уд/мин",
              usual.formatted(.number.precision(.fractionLength(0))), locale: locale)
          )
          .font(.subheadline)
          Text(
            L10n.format(
              "Тренировок для сравнения: %@", String(report.comparisonCount), locale: locale)
          )
          .font(.caption).foregroundStyle(.secondary)
        } else {
          Text(L10n.text("Пока нет прошлых измерений для сравнения.", locale: locale))
            .font(.caption).foregroundStyle(.secondary)
        }
      }
      if exerciseRowID != nil {
        Text(
          L10n.text(
            "Показаны только измерения, записанные при выбранном упражнении.", locale: locale)
        )
        .font(.caption).foregroundStyle(.secondary)
      }
      if let error = model.error {
        Text(L10n.text(error, locale: locale)).foregroundStyle(.red)
        Button(L10n.text("Повторить", locale: locale)) { request += 1 }.disabled(model.loading)
      }
      if exerciseRowID == nil, model.recording?.isLiveSensorRecording != true {
        Button(
          L10n.text(
            store.healthData.provider(for: .heartRate) == .miFitness
              ? "Загрузить пульс из Mi Fitness" : "Загрузить пульс из «Здоровья»", locale: locale)
        ) {
          importHealth = true
          request += 1
        }.disabled(model.loading)
      }
      Text(
        L10n.text(
          "Разрывы графика означают отсутствие измерений. Средний пульс рассчитан по сохранённым точкам.",
          locale: locale)
      )
      .font(.caption).foregroundStyle(.secondary)
    }.fitCard()
      .task(id: request) {
        let shouldImport = importHealth
        importHealth = false
        await model.load(
          workout, importHealth: shouldImport, exerciseRowID: exerciseRowID,
          history: store.workouts, links: store.exerciseLinks)
      }
      .onChange(of: exerciseRowID) { request += 1 }
      .onChange(of: workout) { request += 1 }
      .onChange(of: store.workouts) { request += 1 }
      .onChange(of: store.exerciseLinks) { request += 1 }
  }
}
