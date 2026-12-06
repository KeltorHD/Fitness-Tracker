import Charts
import FitLifeCore
import SwiftUI

struct NutritionWaterCard: View {
  @Environment(\.locale) private var locale
  @Environment(\.calendar) private var calendar
  @Environment(\.fitnessColorTheme) private var theme
  @State private var showsHistory = false
  let model: NutritionDiaryModel
  let date: Date
  let customAmount: () -> Void
  let edit: (WaterEntry) -> Void
  let delete: (WaterEntry) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack(alignment: .top) {
        Label(L10n.text("Вода", locale: locale), systemImage: "drop.fill").font(.headline)
        Spacer(minLength: 8)
        VStack(alignment: .trailing, spacing: 4) {
          Text(L10n.format("%@ мл", model.waterTotal.formatted(), locale: locale))
            .font(.title2.bold()).monospacedDigit().accessibilityIdentifier("waterTotal")
          if let goal = model.goal?.waterMilliliters {
            Text(L10n.format("Цель воды: %@ мл", goal.formatted(), locale: locale))
              .font(.caption).foregroundStyle(.secondary)
          }
        }
      }
      if let goal = model.goal?.waterMilliliters {
        ProgressView(value: min(model.waterTotal / goal, 1)).tint(theme.accent)
          .accessibilityLabel(L10n.text("Вода", locale: locale))
      }
      ViewThatFits(in: .horizontal) {
        HStack { actions }
        VStack(alignment: .leading, spacing: 8) { actions }
      }.buttonStyle(.bordered).controlSize(.regular)
      Button(L10n.text("Записать объём и время", locale: locale), action: customAmount)
        .buttonStyle(.borderless).accessibilityIdentifier("logWater")
      if model.waterToday.isEmpty {
        Text(
          L10n.text(
            "Сегодняшние и прошлые приёмы воды можно записать с точным временем.", locale: locale)
        )
        .font(.caption).foregroundStyle(.secondary)
      } else {
        DisclosureGroup(isExpanded: $showsHistory) {
          ForEach(model.waterToday) { entry in
            HStack {
              Button {
                edit(entry)
              } label: {
                HStack {
                  Text(entry.date, format: .dateTime.hour().minute())
                    .foregroundStyle(.secondary)
                  Spacer(minLength: 12)
                  Text(L10n.format("%@ мл", entry.milliliters.formatted(), locale: locale))
                    .fontWeight(.medium)
                  Image(systemName: "pencil").font(.caption).foregroundStyle(.secondary)
                }.padding(.vertical, 8).contentShape(.rect)
              }.buttonStyle(.plain).accessibilityIdentifier("waterEntry_\(entry.id)")
              Button(
                L10n.text("Удалить запись воды", locale: locale), systemImage: "trash",
                role: .destructive
              ) {
                delete(entry)
              }.labelStyle(.iconOnly).buttonStyle(.borderless)
                .frame(minWidth: 44, minHeight: 44)
            }
          }
        } label: {
          Label(L10n.text("История воды за день", locale: locale), systemImage: "clock")
            .font(.subheadline)
        }.accessibilityIdentifier("waterHistory")
        if let last = model.waterToday.first {
          Button(
            L10n.text("Убрать последнюю запись воды", locale: locale),
            systemImage: "arrow.uturn.backward"
          ) { model.deleteWater(last) }
          .buttonStyle(.borderless).font(.caption).accessibilityIdentifier("undoWater")
        }
      }
    }.fitCard()
  }
  @ViewBuilder private var actions: some View {
    ForEach([150, 250, 500], id: \.self) { amount in
      Button(L10n.format("+ %@ мл", String(amount), locale: locale)) {
        model.addWater(Double(amount), on: date, calendar: calendar)
      }.accessibilityIdentifier("addWater_\(amount)")
    }
  }
}

struct NutritionWaterEditor: View {
  @Environment(\.locale) private var locale
  @Environment(\.dismiss) private var dismiss
  let model: NutritionDiaryModel
  private let original: WaterEntry
  private let workspaceID: UUID
  @State private var date: Date
  @State private var amount: String
  @State private var error: String?

  init(model: NutritionDiaryModel, entry: WaterEntry) {
    self.model = model
    original = entry
    workspaceID = model.workspaceID
    _date = State(initialValue: entry.date)
    _amount = State(initialValue: entry.milliliters > 0 ? String(entry.milliliters) : "")
  }
  var body: some View {
    Form {
      Section {
        DatePicker(L10n.text("Дата и время", locale: locale), selection: $date)
          .accessibilityIdentifier("waterDate")
        HStack {
          Text(L10n.text("Объём, мл", locale: locale))
          TextField(L10n.text("Объём, мл", locale: locale), text: $amount)
            .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
            .accessibilityIdentifier("waterAmount")
        }
      } footer: {
        Text(
          L10n.text(
            "Каждый приём сохраняется отдельно. Объём и время можно изменить в истории воды.",
            locale: locale))
      }
      if let error { Text(L10n.text(error, locale: locale)).foregroundStyle(.red) }
    }.scrollDismissesKeyboard(.interactively)
      .navigationTitle(L10n.text("Записать воду", locale: locale))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(L10n.text("Отмена", locale: locale)) { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button(L10n.text("Сохранить", locale: locale)) { save() }
            .accessibilityIdentifier("saveWaterEntry")
        }
      }
  }
  private func save() {
    guard model.workspaceID == workspaceID else {
      dismiss()
      return
    }
    do {
      let value = try NutritionInput.number(amount)
      let entry = WaterEntry(id: original.id, date: date, milliliters: value)
      try entry.validate()
      if model.saveWater(entry) { dismiss() } else { error = model.error }
    } catch { self.error = error.localizedDescription }
  }
}

struct NutritionCopyView: View {
  @Environment(\.locale) private var locale
  @Environment(\.calendar) private var calendar
  @Environment(\.dismiss) private var dismiss
  let model: NutritionDiaryModel
  let date: Date
  let meal: MealKind?
  private let workspaceID: UUID
  @State private var target: Date
  @State private var copied = false
  init(model: NutritionDiaryModel, date: Date, meal: MealKind?, calendar: Calendar) {
    self.model = model
    self.date = date
    self.meal = meal
    self.workspaceID = model.workspaceID
    _target = State(initialValue: calendar.date(byAdding: .day, value: 1, to: date) ?? date)
  }
  var body: some View {
    Form {
      Text(date, format: .dateTime.day().month(.wide).year())
      Text(L10n.text(meal?.title ?? "Все приёмы пищи", locale: locale))
      DatePicker(
        L10n.text("Копировать на дату", locale: locale), selection: $target,
        displayedComponents: .date)
      Text(
        L10n.text(
          "Создадутся новые записи с теми же порциями, составом и заметками. Исходный день не изменится.",
          locale: locale)
      ).font(.footnote).foregroundStyle(.secondary)
      Button(L10n.text("Скопировать", locale: locale)) {
        guard !copied, model.workspaceID == workspaceID else { return }
        if model.copyMeals(from: date, meal: meal, to: target, calendar: calendar) {
          copied = true
          dismiss()
        }
      }.disabled(copied).accessibilityIdentifier("confirmCopyNutrition")
      if let error = model.error { Text(L10n.text(error, locale: locale)).foregroundStyle(.red) }
    }.navigationTitle(L10n.text("Копировать питание", locale: locale))
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(L10n.text("Отмена", locale: locale)) { dismiss() }
        }
      }
  }
}

struct NutritionWeekView: View {
  @Environment(\.locale) private var locale
  @Environment(\.fitnessColorTheme) private var theme
  let model: NutritionDiaryModel
  var body: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 16) {
        if let start = model.week.first?.date, let end = model.week.last?.date {
          Text(
            start.formatted(.dateTime.locale(locale).day().month()) + " – "
              + end.formatted(.dateTime.locale(locale).day().month())
          )
          .font(.subheadline).foregroundStyle(.secondary)
        }
        VStack(alignment: .leading, spacing: 12) {
          Text(L10n.text("Калории по дням", locale: locale)).font(.headline)
          Chart(model.week.filter { $0.entryCount > $0.incompleteCount }) { day in
            BarMark(
              x: .value(L10n.text("Дата", locale: locale), day.date, unit: .day),
              y: .value(L10n.text("Калории, ккал", locale: locale), day.total.calories)
            )
            .foregroundStyle(theme.accent)
          }.frame(height: 180)
          Text(
            L10n.text(
              "Дни без записей не означают нулевое потребление. Записи без КБЖУ делают итог неполным.",
              locale: locale)
          ).font(.caption).foregroundStyle(.secondary)
        }.fitCard()
        ForEach(model.week) { day in
          VStack(alignment: .leading, spacing: 8) {
            Text(day.date, format: .dateTime.weekday(.wide).day().month()).font(.headline)
            if day.entryCount > day.incompleteCount {
              Text(
                L10n.format(
                  "%@ ккал", day.total.calories.formatted(.number.precision(.fractionLength(0))),
                  locale: locale))
              NutrientValues(value: day.total)
              if day.incompleteCount > 0 {
                Text(L10n.text("КБЖУ не заполнены", locale: locale)).font(.caption).foregroundStyle(
                  .secondary)
              }
            } else {
              Text(
                L10n.text(
                  day.entryCount > 0 ? "КБЖУ не заполнены" : "Нет записей питания", locale: locale)
              ).foregroundStyle(.secondary)
            }
            if day.waterMilliliters > 0 {
              Text(L10n.format("Вода: %@ мл", day.waterMilliliters.formatted(), locale: locale))
            }
          }.frame(maxWidth: .infinity, alignment: .leading).fitCard()
        }
      }.padding(16)
    }.background(FitTheme.paper).navigationTitle(L10n.text("Питание за 7 дней", locale: locale))
  }
}
