import Charts
import FitLifeCore
import SwiftUI

struct HealthChartsView: View {
  @Environment(\.fitnessColorTheme) private var colorTheme
  @Environment(\.locale) private var locale
  @Environment(AppStore.self) private var store

  var body: some View {
    @Bindable var model = store.healthCharts
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        CurrentHeartRateView(tracker: store.tracker, health: model).fitCard()
        Toggle(
          L10n.text(
            "Показывать пульс и шаги", locale: locale),
          isOn: $model.enabled
        )
        .accessibilityIdentifier("enableHealthCharts")
        Text(
          L10n.text(
            "Пульс и шаги берутся из основных источников, выбранных для этих показателей. Данные Mi Fitness обновляются после синхронизации устройства с облаком. Для обновления нажмите «Обновить показатели».",
            locale: locale)
        ).font(.footnote).foregroundStyle(.secondary)
        NavigationLink(L10n.text("Источники здоровья", locale: locale)) {
          HealthDataView(sources: store.healthData)
        }
        NavigationLink(L10n.text("Трекер", locale: locale)) { TrackerView(model: store.tracker) }
        if model.enabled {
          DatePicker(
            L10n.text("День", locale: locale), selection: $model.day, in: ...Date(),
            displayedComponents: .date)
          Button(
            L10n.text(model.loading ? "Чтение показателей…" : "Обновить показатели", locale: locale)
          ) { model.retry() }
          .disabled(model.loading).accessibilityIdentifier("refreshHealthCharts")
          HealthReadFeedback(
            loading: model.loading, completedAt: model.updatedAt,
            hasData: model.snapshot.map {
              !$0.heartRate.isEmpty || $0.steps.contains { $0.steps != nil }
            } ?? false,
            changed: model.updateChanged, failed: model.error != nil,
            detail: model.snapshot.map {
              L10n.format(
                "Измерений пульса за день: %@. Дней с данными о шагах: %@ из 7.",
                String($0.heartRate.count), String($0.steps.filter { $0.steps != nil }.count),
                locale: locale)
            })
          if let snapshot = model.snapshot {
            if !snapshot.unavailableMetrics.isEmpty {
              Text(
                L10n.text(
                  "Часть показателей недоступна. Проверьте основные источники здоровья и повторите чтение.",
                  locale: locale)
              )
              .font(.footnote).foregroundStyle(.red)
            }
            if snapshot.isCached {
              Text(
                L10n.text(
                  "Источник недоступен. Показана последняя сохранённая копия этого периода.",
                  locale: locale)
              )
              .font(.footnote).foregroundStyle(.secondary)
            }
            if model.points.isEmpty && snapshot.steps.allSatisfy({ $0.steps == nil }) {
              Text(
                L10n.text(
                  "Нет доступных данных. Проверьте подключение, синхронизацию и разрешения основных источников здоровья.",
                  locale: locale)
              ).font(.footnote).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 14) {
              Label(L10n.text("Пульс за день", locale: locale), systemImage: "heart.fill")
                .font(.headline)
              if model.points.isEmpty {
                Text(L10n.text("Нет записанных измерений пульса.", locale: locale))
                  .foregroundStyle(.secondary)
              } else {
                HeartRateLineChart(points: model.points).frame(height: 230)
                  .accessibilityIdentifier("dailyHeartRateChart")
              }
              Text(
                L10n.text("Разрывы графика означают отсутствие измерений.", locale: locale)
              ).font(.caption).foregroundStyle(.secondary)
            }.fitCard()
            VStack(alignment: .leading, spacing: 14) {
              Label(L10n.text("Шаги за 7 дней", locale: locale), systemImage: "figure.walk")
                .font(.headline)
              if snapshot.steps.allSatisfy({ $0.steps == nil }) {
                Text(L10n.text("Нет доступных данных о шагах.", locale: locale))
                  .foregroundStyle(.secondary)
              } else {
                Chart(snapshot.steps) { day in
                  if let count = day.steps {
                    BarMark(
                      x: .value(L10n.text("День", locale: locale), day.date, unit: .day),
                      y: .value(L10n.text("Шаги", locale: locale), count)
                    )
                    .foregroundStyle(colorTheme.accent)
                  }
                }.frame(height: 200).accessibilityIdentifier("dailyStepsChart")
                ForEach(snapshot.steps) { day in
                  LabeledContent {
                    Text(day.steps.map { $0.formatted(.number.locale(locale)) } ?? "—")
                  } label: {
                    Text(day.date, format: .dateTime.day().month(.abbreviated))
                  }.font(.subheadline)
                }
              }
              Text(
                L10n.text(
                  "Прочерк означает отсутствие доступных данных, а не ноль шагов.", locale: locale)
              ).font(.caption).foregroundStyle(.secondary)
            }.fitCard()
          }
          if let error = model.error {
            Text(L10n.text(error, locale: locale)).foregroundStyle(.red)
            Button(L10n.text("Повторить", locale: locale)) { model.retry() }
          }
        }
      }.padding(16)
    }
    .background(FitTheme.paper).navigationTitle(L10n.text("Пульс и шаги", locale: locale))
  }
}

struct HeartRateLineChart: View {
  @Environment(\.fitnessColorTheme) private var colorTheme
  @Environment(\.locale) private var locale
  let points: [HeartRateChartPoint]
  @State private var rawSelectedDate: Date?
  @State private var selectedPointDate: Date?

  private var selectedPoint: HeartRateChartPoint? {
    guard let selectedPointDate,
      let point = HeartRateChartPoint.nearest(to: selectedPointDate, in: points),
      point.reading.date == selectedPointDate
    else { return nil }
    return point
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      if let selectedPoint {
        HStack(alignment: .firstTextBaseline) {
          Text(value(selectedPoint)).font(.headline).monospacedDigit()
          Spacer(minLength: 8)
          Text(selectedPoint.reading.date, format: .dateTime.day().month().hour().minute().second())
            .font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("selectedHeartRateReading")
      } else {
        Text(L10n.text("Нажмите на график, чтобы увидеть пульс и время измерения.", locale: locale))
          .font(.caption).foregroundStyle(.secondary)
      }
      Chart {
        ForEach(points) { point in
          LineMark(
            x: .value(L10n.text("Время", locale: locale), point.reading.date),
            y: .value(L10n.text("уд/мин", locale: locale), point.reading.beatsPerMinute),
            series: .value("Segment", point.segment)
          )
          .accessibilityHidden(true)
          PointMark(
            x: .value(L10n.text("Время", locale: locale), point.reading.date),
            y: .value(L10n.text("уд/мин", locale: locale), point.reading.beatsPerMinute)
          )
          .symbolSize(8)
          .accessibilityLabel(Text(point.reading.date, format: .dateTime.hour().minute().second()))
          .accessibilityValue(Text(value(point)))
        }
        if let selectedPoint {
          RuleMark(x: .value(L10n.text("Время", locale: locale), selectedPoint.reading.date))
            .foregroundStyle(.secondary)
            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4]))
            .accessibilityHidden(true)
          PointMark(
            x: .value(L10n.text("Время", locale: locale), selectedPoint.reading.date),
            y: .value(L10n.text("уд/мин", locale: locale), selectedPoint.reading.beatsPerMinute)
          )
          .symbolSize(75).accessibilityHidden(true)
        }
      }
      .foregroundStyle(colorTheme.accent)
      .chartYScale(domain: .automatic(includesZero: false))
      .chartXSelection(value: $rawSelectedDate)
      .accessibilityLabel(L10n.text("Пульс", locale: locale))
      .accessibilityValue(
        selectedPoint.map {
          value($0) + " · "
            + $0.reading.date.formatted(.dateTime.hour().minute().second().locale(locale))
        } ?? L10n.text("Нажмите на график, чтобы увидеть пульс и время измерения.", locale: locale)
      )
      .accessibilityAdjustableAction { direction in
        guard !points.isEmpty else { return }
        let index = selectedPoint.flatMap { selected in points.firstIndex { $0.id == selected.id } }
        switch direction {
        case .increment: selectedPointDate = points[min(points.count - 1, (index ?? -1) + 1)].id
        case .decrement: selectedPointDate = points[max(0, (index ?? points.count) - 1)].id
        @unknown default: break
        }
      }
    }
    .onChange(of: rawSelectedDate) {
      // Keep the inspected reading visible after the finger lifts.
      if let rawSelectedDate {
        selectedPointDate = HeartRateChartPoint.nearest(to: rawSelectedDate, in: points)?.id
      }
    }
    .onChange(of: points) {
      if selectedPoint == nil {
        selectedPointDate = nil
        rawSelectedDate = nil
      }
    }
  }

  private func value(_ point: HeartRateChartPoint) -> String {
    let number = point.reading.beatsPerMinute.formatted(
      .number.locale(locale).precision(.fractionLength(0...1)))
    return L10n.format("%@ уд/мин", number, locale: locale)
  }
}

struct CurrentHeartRateView: View {
  @Environment(\.fitnessColorTheme) private var colorTheme
  @Environment(\.locale) private var locale
  let tracker: TrackerViewModel
  let health: HealthChartsViewModel
  var compact = false
  var showsDetails = false
  var openSettings: (() -> Void)? = nil

  private var reading: HeartRateReading? {
    if tracker.mode == .bluetooth, tracker.bluetooth.connection == .connected {
      return tracker.bluetooth.reading
    }
    if tracker.live.state == .running { return tracker.live.reading }
    return health.snapshot?.latestHeartRate
  }
  private var source: String? {
    if tracker.mode == .bluetooth, tracker.bluetooth.connection == .connected {
      return tracker.bluetooth.deviceName ?? L10n.text("Bluetooth-пульсометр", locale: locale)
    }
    if tracker.live.state == .running {
      return L10n.text(
        tracker.deviceProfile == .appleWatch
          ? "Источник: Apple Watch" : "Пульс во время тренировки", locale: locale)
    }
    return health.snapshot?.heartRateSource
  }

  var body: some View {
    TimelineView(.periodic(from: .now, by: 1)) { timeline in
      Group {
        if compact {
          VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
              Label(L10n.text("Пульс", locale: locale), systemImage: "heart.fill")
                .foregroundStyle(colorTheme.accent)
              if let openSettings {
                Button(action: openSettings) {
                  Image(systemName: "slider.horizontal.3").frame(width: 44, height: 44)
                }.buttonStyle(.plain).foregroundStyle(.secondary)
                  .accessibilityLabel(L10n.text("Настройки пульса", locale: locale))
                  .accessibilityIdentifier("openWorkoutTracker")
              }
              Spacer(minLength: 4)
              if let reading, isFresh(at: timeline.date) {
                Text(reading.beatsPerMinute, format: .number.precision(.fractionLength(0)))
                  .monospacedDigit()
              } else {
                Text("—").foregroundStyle(.secondary)
                  .accessibilityLabel(L10n.text("Нет свежего измерения", locale: locale))
              }
              Text(L10n.text("уд/мин", locale: locale)).foregroundStyle(.secondary)
            }
            .font(.subheadline).frame(minHeight: 44)
            if showsDetails, let reading {
              Text(
                L10n.text(
                  isFresh(at: timeline.date) ? "Свежее измерение" : "Последнее измерение",
                  locale: locale)
              )
              .font(.caption).foregroundStyle(.secondary)
              Text(
                reading.date, format: .dateTime.day().month(.abbreviated).hour().minute().second()
              )
              .font(.caption).foregroundStyle(.secondary)
              if let source { Text(source).font(.caption).foregroundStyle(.secondary) }
            }
          }
        } else {
          VStack(alignment: .leading, spacing: 8) {
            Label(L10n.text("Текущий пульс", locale: locale), systemImage: "heart.fill").font(
              .headline)
            if let reading {
              HStack(alignment: .firstTextBaseline) {
                Text(reading.beatsPerMinute, format: .number.precision(.fractionLength(0)))
                  .font(.title2.bold()).monospacedDigit()
                Text(L10n.text("уд/мин", locale: locale))
              }
              let fresh = isFresh(at: timeline.date)
              Text(L10n.text(fresh ? "Свежее измерение" : "Последнее измерение", locale: locale))
                .font(.caption).foregroundStyle(fresh ? colorTheme.accent : FitTheme.muted)
              Text(
                reading.date, format: .dateTime.day().month(.abbreviated).hour().minute().second()
              )
              .font(.caption).foregroundStyle(.secondary)
              if let source { Text(source).font(.caption).foregroundStyle(.secondary) }
            } else {
              Text(L10n.text("Нет свежего измерения", locale: locale)).foregroundStyle(.secondary)
            }
          }
        }
      }.transaction { $0.animation = nil }
        .accessibilityElement(children: openSettings == nil ? .combine : .contain)
        .accessibilityIdentifier("currentHeartRate")
    }
  }
  private func isFresh(at date: Date) -> Bool {
    reading?.isFreshForDisplay(at: date) == true
      && (tracker.bluetooth.connection == .connected || tracker.live.state == .running
        || health.observing)
  }
}

struct WorkoutLiveHeartRateChart: View {
  @Environment(AppStore.self) private var store
  @Environment(\.locale) private var locale
  let workoutID: UUID
  var exerciseRowID: UUID? = nil
  var isExpanded = true
  var onToggle: (() -> Void)? = nil
  let openSettings: () -> Void
  let openCharts: () -> Void
  var compactHeader = false
  var chartHeight: CGFloat = 170
  private var recordedPoints: [HeartRateChartPoint] {
    guard store.tracker.recording?.workoutID == workoutID else { return [] }
    guard let exerciseRowID else { return store.tracker.chartPoints }
    return store.tracker.exerciseChartPoints[exerciseRowID] ?? []
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .top, spacing: 8) {
        if let onToggle {
          Button(action: onToggle) {
            HStack(alignment: .top, spacing: 8) {
              CurrentHeartRateView(
                tracker: store.tracker, health: store.healthCharts, compact: true,
                showsDetails: isExpanded && !compactHeader
              ).frame(maxWidth: .infinity, alignment: .leading)
              Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                .foregroundStyle(.secondary).frame(minWidth: 44, minHeight: 44)
            }.contentShape(.rect)
          }
          .buttonStyle(.plain)
          .accessibilityLabel(
            L10n.text(
              isExpanded ? "Свернуть карточку пульса" : "Развернуть карточку пульса", locale: locale
            )
          )
          .accessibilityIdentifier("toggleWorkoutHeartRateCard")
        } else {
          CurrentHeartRateView(
            tracker: store.tracker, health: store.healthCharts, compact: true,
            showsDetails: isExpanded && !compactHeader, openSettings: openSettings
          ).frame(maxWidth: .infinity, alignment: .leading)
        }
        if !isExpanded, onToggle != nil {
          Button(action: openSettings) {
            Image(systemName: "slider.horizontal.3").frame(minWidth: 44, minHeight: 44)
          }.buttonStyle(.plain).foregroundStyle(.secondary)
            .accessibilityLabel(L10n.text("Настройки пульса", locale: locale))
            .accessibilityIdentifier("openWorkoutTracker")
        }
      }
      if isExpanded {
        if !recordedPoints.isEmpty {
          HeartRateLineChart(points: recordedPoints).frame(height: chartHeight)
            .accessibilityIdentifier("liveWorkoutHeartRateChart")
        } else if exerciseRowID == nil, !store.healthCharts.workoutPoints.isEmpty {
          HeartRateLineChart(points: store.healthCharts.workoutPoints).frame(height: chartHeight)
            .accessibilityIdentifier("liveWorkoutHeartRateChart")
        } else {
          Text(L10n.text("Нет записанных измерений пульса.", locale: locale))
            .font(.caption).foregroundStyle(.secondary)
        }
        if let error = store.tracker.error {
          Text(L10n.text(error, locale: locale)).font(.caption).foregroundStyle(.red)
        }
      }
      if isExpanded {
        HStack(spacing: 12) {
          Button(action: openSettings) {
            Label(L10n.text("Настройки пульса", locale: locale), systemImage: "slider.horizontal.3")
              .font(.caption).frame(minHeight: 44)
          }.accessibilityIdentifier("openWorkoutTracker")
          Spacer(minLength: 0)
          Button(L10n.text("Пульс и шаги", locale: locale), action: openCharts)
            .font(.caption).frame(minHeight: 44)
            .accessibilityIdentifier("openHealthCharts")
        }.buttonStyle(.plain).foregroundStyle(.secondary)
      }
    }
  }
}
