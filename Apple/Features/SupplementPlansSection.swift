import FitLifeCore
import SwiftUI
import UIKit

struct SupplementPlansSection: View {
  @Environment(\.locale) private var locale
  @Environment(\.fitnessColorTheme) private var theme
  let model: NutritionDiaryModel
  let date: Date
  let take: (SupplementEntry) -> Void

  var body: some View {
    Section {
      NavigationLink {
        SupplementPlansView(model: model, date: date)
      } label: {
        Label(L10n.text("Расписания добавок", locale: locale), systemImage: "calendar.badge.clock")
      }.accessibilityIdentifier("supplementPlans").cardListRow()
      if model.reminderStatus != nil {
        Label(
          L10n.text("Проверьте напоминания в расписаниях", locale: locale),
          systemImage: "bell.badge"
        )
        .font(.caption).foregroundStyle(.secondary).cardListRow()
      }
      if !model.plannedSupplements.isEmpty {
        VStack(alignment: .leading, spacing: 14) {
          Text(L10n.text("Осталось по расписанию", locale: locale)).font(.headline)
          ForEach(model.plannedSupplements) { entry in
            Button {
              take(entry)
            } label: {
              HStack(spacing: 12) {
                Image(systemName: "circle").font(.title2).foregroundStyle(theme.accent)
                VStack(alignment: .leading, spacing: 4) {
                  Text(
                    entry.name.isEmpty ? L10n.text(entry.kind.title, locale: locale) : entry.name
                  )
                  .font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                  Text(
                    entry.amount.formatted() + " " + L10n.text(entry.unit.symbol, locale: locale)
                  )
                  .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Text(entry.scheduledFor ?? entry.date, format: .dateTime.hour().minute())
                  .font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
              }.frame(minHeight: 44).contentShape(.rect)
            }.buttonStyle(.plain).accessibilityIdentifier("scheduledSupplement_\(entry.id)")
              .accessibilityHint(L10n.text("Отметить приём", locale: locale))
          }
        }.fitCard().cardListRow()
      }
    } header: {
      Text(L10n.text("Добавки", locale: locale)).font(.headline).textCase(nil)
    }
  }
}

private struct SupplementPlansView: View {
  @Environment(\.locale) private var locale
  @Environment(\.openURL) private var openURL
  @State private var permissionTask: Task<Void, Never>?
  @State private var editing: SupplementPlan?
  @State private var deleting: SupplementPlan?
  let model: NutritionDiaryModel
  let date: Date

  var body: some View {
    List {
      if let error = model.error {
        Text(L10n.text(error, locale: locale)).foregroundStyle(.red).cardListRow()
      }
      if let status = model.reminderStatus {
        Section {
          Text(L10n.text(status, locale: locale)).font(.subheadline).cardListRow()
          Button(L10n.text("Разрешить уведомления", locale: locale)) {
            permissionTask?.cancel()
            permissionTask = Task { await model.authorizeReminders() }
          }.cardListRow()
          Button(L10n.text("Настройки уведомлений", locale: locale)) {
            if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
              openURL(url)
            }
          }.cardListRow()
          Button(L10n.text("Обновить напоминания", locale: locale)) { model.refreshReminders() }
            .cardListRow()
        }
      }
      if model.plans.isEmpty {
        ContentUnavailableView(
          L10n.text("Нет расписаний добавок", locale: locale), systemImage: "pills",
          description: Text(
            L10n.text(
              "Задайте количество, дни и несколько времён приёма. Фактический приём отмечается отдельно в дневнике.",
              locale: locale))
        ).cardListRow()
      }
      ForEach(
        model.plans.sorted {
          let first = $0.prototype.name.isEmpty ? $0.prototype.kind.title : $0.prototype.name
          let second = $1.prototype.name.isEmpty ? $1.prototype.kind.title : $1.prototype.name
          return first == second
            ? $0.id.uuidString < $1.id.uuidString
            : first.localizedStandardCompare(second) == .orderedAscending
        }
      ) { plan in
        Button {
          editing = plan
        } label: {
          VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
              Text(
                plan.prototype.name.isEmpty
                  ? L10n.text(plan.prototype.kind.title, locale: locale) : plan.prototype.name
              )
              .font(.headline)
              Spacer(minLength: 8)
              Image(systemName: plan.enabled ? "calendar" : "pause.circle").foregroundStyle(
                .secondary)
            }
            Text(
              plan.prototype.amount.formatted() + " "
                + L10n.text(plan.prototype.unit.symbol, locale: locale)
            )
            .font(.subheadline)
            Text(recurrence(plan)).font(.subheadline).foregroundStyle(.secondary)
            Text(
              plan.times.map { String(format: "%02d:%02d", $0 / 60, $0 % 60) }.joined(
                separator: " · ")
            )
            .font(.subheadline.weight(.medium)).monospacedDigit()
            Text(
              L10n.format("Начало: %@", dateText(plan.startDate, plan: plan), locale: locale)
            ).font(.caption).foregroundStyle(.secondary)
            if let end = plan.endDate {
              Text(L10n.format("Окончание: %@", dateText(end, plan: plan), locale: locale))
                .font(.caption).foregroundStyle(.secondary)
            }
            Text(
              TimeZone(identifier: plan.timeZoneID)?.localizedName(for: .generic, locale: locale)
                ?? plan.timeZoneID
            ).font(.caption).foregroundStyle(.secondary)
            if !plan.enabled {
              Text(L10n.text("Расписание приостановлено", locale: locale)).font(.caption)
            }
            if plan.remindersEnabled {
              Label(L10n.text("Напоминания включены", locale: locale), systemImage: "bell").font(
                .caption)
            }
          }.foregroundStyle(.primary).frame(maxWidth: .infinity, alignment: .leading).fitCard()
        }.buttonStyle(.plain).cardListRow().accessibilityIdentifier("supplementPlan_\(plan.id)")
          .contextMenu {
            Button(L10n.text("Изменить", locale: locale)) { editing = plan }
            Button(L10n.text("Удалить", locale: locale), role: .destructive) { deleting = plan }
          }
          .swipeActions(allowsFullSwipe: false) {
            Button(L10n.text("Удалить", locale: locale), role: .destructive) { deleting = plan }
          }
      }
      Button(
        L10n.text("Добавить расписание приёма", locale: locale), systemImage: "calendar.badge.plus"
      ) {
        editing = SupplementPlan(
          prototype: SupplementEntry(date: date, kind: .creatine, amount: 0), startDate: date)
      }.accessibilityIdentifier("addSupplementPlan").cardListRow()
    }.listStyle(.plain).scrollContentBackground(.hidden).background(FitTheme.paper)
      .navigationTitle(L10n.text("Расписания добавок", locale: locale))
      .navigationBarTitleDisplayMode(.inline)
      .sheet(item: $editing) { plan in
        SupplementEntryEditor(diary: model, entry: plan.prototype, plan: plan)
      }
      .confirmationDialog(
        L10n.text("Удалить расписание? История приёмов сохранится.", locale: locale),
        isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
        titleVisibility: .visible
      ) {
        Button(L10n.text("Удалить", locale: locale), role: .destructive) {
          if let deleting { model.deletePlan(deleting) }
          deleting = nil
        }
      }
      .onAppear { model.isPresenting = true }
      .onDisappear {
        permissionTask?.cancel()
        model.isPresenting = false
      }
  }

  private func recurrence(_ plan: SupplementPlan) -> String {
    switch plan.recurrence {
    case .daily: L10n.text(plan.recurrence.title, locale: locale)
    case .intervalDays: L10n.format("Интервал, дней: %@", String(plan.intervalDays), locale: locale)
    case .weekdays:
      WorkoutWeekday.allCases.filter { plan.weekdays.contains($0.rawValue) }
        .map { L10n.text($0.title, locale: locale) }.joined(separator: ", ")
    }
  }
  private func dateText(_ date: Date, plan: SupplementPlan) -> String {
    var format = Date.FormatStyle.dateTime.locale(locale).day().month().year()
    format.timeZone = TimeZone(identifier: plan.timeZoneID) ?? .current
    return date.formatted(format)
  }
}
