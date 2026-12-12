import FitLifeCore
import SwiftUI
import UIKit

struct NutrientValues: View {
  @Environment(\.locale) private var locale
  let value: Nutrients
  var goal: NutritionGoal? = nil
  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 14) { values }
      VStack(alignment: .leading, spacing: 6) { values }
    }.font(.subheadline).monospacedDigit()
  }
  @ViewBuilder private var values: some View {
    metric("Белки", value.protein, goal?.protein)
    metric("Жиры", value.fat, goal?.fat)
    metric("Углеводы", value.carbohydrates, goal?.carbohydrates)
  }
  private func metric(_ title: String, _ amount: Double, _ target: Double?) -> some View {
    let number = amount.formatted(.number.precision(.fractionLength(0...1)))
    let text = target.map { number + " / " + $0.formatted() } ?? number
    return Text(L10n.text(title, locale: locale) + ": " + L10n.format("%@ г", text, locale: locale))
      .fixedSize(horizontal: false, vertical: true)
  }
}

private enum NutritionSheet: Identifiable {
  case food(FoodEntry)
  case supplement(SupplementEntry)
  case plan(SupplementPlan)
  case water(WaterEntry)
  case copy(MealKind?)
  var id: String {
    switch self {
    case .food(let entry): "food_\(entry.id)"
    case .supplement(let entry): "supplement_\(entry.id)"
    case .plan(let plan): "plan_\(plan.id)"
    case .water(let entry): "water_\(entry.id)"
    case .copy(let meal): "copy_\(meal?.rawValue ?? "all")"
    }
  }
}

private enum NutritionDeletion {
  case water(WaterEntry)
  case food(FoodEntry)
  case supplement(SupplementEntry)
  var title: String {
    switch self {
    case .food: "Удалить запись питания?"
    case .supplement: "Удалить приём добавки?"
    case .water: "Удалить запись воды?"
    }
  }
}

struct NutritionDiaryView: View {
  @Environment(AppStore.self) private var store
  @Environment(\.locale) private var locale
  @Environment(\.calendar) private var calendar
  @Environment(\.scenePhase) private var phase
  @Bindable var model: NutritionDiaryModel
  @Binding var date: Date
  var isSelected: Bool
  @State private var sheet: NutritionSheet?
  @State private var pendingDelete: NutritionDeletion?

  var body: some View {
    List {
      if let error = model.error {
        VStack(alignment: .leading, spacing: 8) {
          Text(L10n.text(error, locale: locale)).foregroundStyle(.red)
          Button(L10n.text("Повторить", locale: locale)) { model.reload() }
        }.cardListRow()
      }
      if let notice = model.notice {
        HStack {
          Label(L10n.text(notice, locale: locale), systemImage: "checkmark.circle")
          Spacer()
          Button(L10n.text("Закрыть", locale: locale), systemImage: "xmark") { model.notice = nil }
            .labelStyle(.iconOnly)
        }.font(.subheadline).cardListRow()
      }
      if model.loaded {
        NavigationLink {
          FoodLibraryView(model: model)
        } label: {
          Label(L10n.text("Мои продукты и рецепты", locale: locale), systemImage: "books.vertical")
        }
        .accessibilityIdentifier("personalFoodLibrary").cardListRow()
        Button {
          store.archiveTransfer.present(content: .nutrition)
        } label: {
          Label(
            L10n.text("Импорт и экспорт питания", locale: locale),
            systemImage: "square.and.arrow.up.on.square")
        }.accessibilityIdentifier("nutritionArchiveTransfer").cardListRow()
        NutritionDiaryInsightsView(day: model.day, date: date, goal: model.goal).cardListRow()
        HStack {
          NavigationLink {
            NutritionGoalEditor(model: model)
          } label: {
            Label(L10n.text("Цели питания", locale: locale), systemImage: "target")
          }
          .accessibilityIdentifier("nutritionGoals")
          Spacer(minLength: 8)
          NavigationLink {
            NutritionWeekView(model: model)
          } label: {
            Label(L10n.text("За 7 дней", locale: locale), systemImage: "chart.bar")
          }
          .accessibilityIdentifier("nutritionWeek")
        }.buttonStyle(.bordered).controlSize(.small).cardListRow()
        Menu {
          Menu(L10n.text("Добавить еду", locale: locale), systemImage: "fork.knife") {
            ForEach(MealKind.allCases, id: \.self) { meal in
              Button(L10n.text(meal.title, locale: locale)) { addFood(meal) }
            }
          }
          Button(L10n.text("Записать воду", locale: locale), systemImage: "drop") { addWater() }
          Menu(L10n.text("Записать приём добавки", locale: locale), systemImage: "pills") {
            ForEach(SupplementKind.allCases, id: \.self) { kind in
              Button(L10n.text(kind.title, locale: locale)) { addSupplement(kind) }
            }
          }
        } label: {
          Label(L10n.text("Добавить запись", locale: locale), systemImage: "plus")
            .frame(maxWidth: .infinity, minHeight: 44)
        }.buttonStyle(.glassProminent).accessibilityIdentifier("nutritionQuickAdd").cardListRow()
        NutritionWaterCard(
          model: model, date: date, customAmount: { addWater() },
          edit: { sheet = .water($0) }, delete: { pendingDelete = .water($0) }
        ).cardListRow()
        ForEach(MealKind.allCases, id: \.self) { meal in
          mealCard(meal).cardListRow()
        }
        SupplementPlansSection(model: model, date: date) {
          sheet = .supplement(model.scheduledIntakeDraft($0))
        }
        NutritionSupplementsSection(
          entries: model.day.supplements, recent: model.recentSupplements,
          add: { addSupplement($0) },
          edit: { sheet = .supplement($0) },
          repeatEntry: { sheet = .supplement(model.repeatedSupplement($0)) },
          delete: { pendingDelete = .supplement($0) },
          createPlan: { entry in
            sheet = .plan(
              SupplementPlan(prototype: model.repeatedSupplement(entry), startDate: date))
          })
        Button(
          L10n.text("Скопировать питание за день", locale: locale), systemImage: "doc.on.doc"
        ) { sheet = .copy(nil) }
        .disabled(model.day.entries.isEmpty).accessibilityIdentifier("copyNutritionDay")
        .cardListRow()
        if !model.savedMeals.isEmpty {
          DisclosureGroup(L10n.text("Сохранённые блюда", locale: locale)) {
            ForEach(model.savedMeals) { entry in
              VStack(alignment: .leading, spacing: 5) {
                Button {
                  sheet = .food(
                    entry.repeated(
                      on: NutritionCalendar.date(on: date, timeOf: .now, calendar: calendar)))
                } label: {
                  FoodEntryRow(entry: entry)
                }.buttonStyle(.plain)
                ForEach(entry.portions) { portion in
                  FoodProductSource(product: portion.product)
                }
              }
            }
          }.cardListRow()
        }
        Section { FoodDatabaseAttribution() }
      }
    }
    .listStyle(.plain).scrollContentBackground(.hidden).background(FitTheme.paper)
    .scrollDismissesKeyboard(.interactively)
    .refreshable { model.reload() }
    .onAppear {
      model.selectDay(date, calendar: calendar)
      model.reload()
    }
    .onDisappear { if sheet == nil { model.isPresenting = false } }
    .onChange(of: date) { model.selectDay(date, calendar: calendar) }
    .onChange(of: calendar) { model.selectDay(date, calendar: calendar) }
    .onChange(of: phase) { if phase == .active && isSelected { model.reload() } }
    .onChange(of: sheet?.id) { model.isPresenting = sheet != nil }
    .sheet(item: $sheet, onDismiss: { model.isPresenting = false }) { value in
      switch value {
      case .food(let entry): FoodEntryEditor(diary: model, entry: entry)
      case .supplement(let entry): SupplementEntryEditor(diary: model, entry: entry)
      case .plan(let plan): SupplementEntryEditor(diary: model, entry: plan.prototype, plan: plan)
      case .water(let entry): NavigationStack { NutritionWaterEditor(model: model, entry: entry) }
      case .copy(let meal):
        NavigationStack {
          NutritionCopyView(model: model, date: date, meal: meal, calendar: calendar)
        }
      }
    }
    .confirmationDialog(
      L10n.text(pendingDelete?.title ?? "Удалить запись питания?", locale: locale),
      isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
      titleVisibility: .visible
    ) {
      Button(L10n.text("Удалить", locale: locale), role: .destructive) {
        switch pendingDelete {
        case .food(let entry): model.delete(entry)
        case .supplement(let entry): model.deleteSupplement(entry)
        case .water(let entry): model.deleteWater(entry)
        case nil: break
        }
        pendingDelete = nil
      }
      Button(L10n.text("Отмена", locale: locale), role: .cancel) { pendingDelete = nil }
    }
  }

  private func addFood(_ meal: MealKind) {
    sheet = .food(
      FoodEntry(
        date: NutritionCalendar.date(on: date, timeOf: .now, calendar: calendar), meal: meal))
  }
  private func addWater() {
    sheet = .water(
      WaterEntry(
        date: NutritionCalendar.date(on: date, timeOf: .now, calendar: calendar), milliliters: 0))
  }
  private func addSupplement(_ kind: SupplementKind) {
    sheet = .supplement(
      SupplementEntry(
        date: NutritionCalendar.date(on: date, timeOf: .now, calendar: calendar), kind: kind,
        amount: 0))
  }
  private func mealCard(_ meal: MealKind) -> some View {
    let entries = model.meals[meal] ?? []
    let known = entries.filter { !$0.needsNutrition }
    return VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .firstTextBaseline) {
        Label(L10n.text(meal.title, locale: locale), systemImage: mealSymbol(meal)).font(.headline)
        Spacer(minLength: 8)
        if !known.isEmpty {
          Text(
            L10n.format(
              "%@ ккал",
              known.reduce(0) { $0 + $1.nutrients.calories }.formatted(
                .number.precision(.fractionLength(0))), locale: locale)
          )
          .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
        }
        Menu {
          Button(L10n.text("Скопировать приём пищи", locale: locale), systemImage: "doc.on.doc") {
            sheet = .copy(meal)
          }.disabled(entries.isEmpty)
        } label: {
          Image(systemName: "ellipsis").frame(minWidth: 44, minHeight: 44)
        }.accessibilityLabel(L10n.text(meal.title, locale: locale))
      }
      if entries.isEmpty {
        Text(L10n.text("Пока нет записей", locale: locale)).font(.subheadline).foregroundStyle(
          .secondary)
      }
      ForEach(entries) { entry in
        HStack(alignment: .top, spacing: 4) {
          Button {
            sheet = .food(entry)
          } label: {
            FoodEntryRow(entry: entry).frame(maxWidth: .infinity, alignment: .leading)
              .contentShape(.rect)
          }.buttonStyle(.plain).accessibilityIdentifier("foodEntry_\(entry.id)")
          Menu {
            Button(L10n.text("Изменить", locale: locale)) { sheet = .food(entry) }
            Button(L10n.text("Повторить на другую дату", locale: locale)) {
              sheet = .food(
                entry.repeated(
                  on: NutritionCalendar.date(on: date, timeOf: entry.date, calendar: calendar)))
            }
            Button(
              L10n.text(
                entry.isSavedMeal ? "Убрать из сохранённых блюд" : "Сохранить блюдо", locale: locale
              )
            ) {
              var updated = entry
              updated.isSavedMeal.toggle()
              model.save(updated)
            }
            Button(L10n.text("Удалить", locale: locale), role: .destructive) {
              pendingDelete = .food(entry)
            }
          } label: {
            Image(systemName: "ellipsis.circle").frame(minWidth: 44, minHeight: 44)
          }.accessibilityLabel(L10n.text("Действия с записью питания", locale: locale))
        }
        ForEach(entry.portions) { portion in
          FoodProductSource(product: portion.product)
        }
        Divider()
      }
      if !entries.isEmpty && known.count != entries.count {
        Label(
          L10n.text("Есть записи без КБЖУ — итог неполный", locale: locale),
          systemImage: "info.circle"
        )
        .font(.caption).foregroundStyle(.secondary)
      }
      Button(L10n.text("Добавить еду", locale: locale), systemImage: "plus.circle.fill") {
        addFood(meal)
      }
      .buttonStyle(.borderless).accessibilityIdentifier("addFood_\(meal.rawValue)")
    }.fitCard()
  }
  private func mealSymbol(_ meal: MealKind) -> String {
    switch meal {
    case .breakfast: "sunrise"
    case .lunch: "sun.max"
    case .dinner: "moon"
    case .snack: "carrot"
    }
  }

}

struct FoodEntryRow: View {
  @Environment(\.locale) private var locale
  let entry: FoodEntry
  var body: some View {
    HStack(alignment: .top, spacing: 12) {
      if let data = entry.photo, let image = UIImage(data: data) {
        Image(uiImage: image).resizable().scaledToFill().frame(width: 60, height: 60).clipped()
          .clipShape(.rect(cornerRadius: 12)).accessibilityHidden(true)
      }
      VStack(alignment: .leading, spacing: 5) {
        HStack(alignment: .firstTextBaseline) {
          Text(entry.title).font(.headline)
          Spacer(minLength: 8)
          Text(entry.date, format: .dateTime.hour().minute()).font(.caption)
            .foregroundStyle(.secondary)
        }
        if !entry.portions.isEmpty {
          Text(
            entry.portions.prefix(3).map { portion in
              portion.product.name + " · "
                + portion.amount.formatted(.number.precision(.fractionLength(0...1)))
                + " " + L10n.text(portion.product.unit.symbol, locale: locale)
            }.joined(separator: ", ")
          )
          .font(.caption).foregroundStyle(.secondary)
        }
        if entry.needsNutrition {
          Text(L10n.text("КБЖУ не заполнены", locale: locale)).foregroundStyle(.secondary)
        } else {
          Text(
            L10n.format(
              "%@ ккал", entry.nutrients.calories.formatted(.number.precision(.fractionLength(0))),
              locale: locale))
          NutrientValues(value: entry.nutrients)
        }
        if !entry.note.isEmpty { Text(entry.note).font(.caption).foregroundStyle(.secondary) }
      }
    }.foregroundStyle(.primary).accessibilityElement(children: .combine)
  }
}

struct FoodDatabaseAttribution: View {
  @Environment(\.locale) private var locale
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(L10n.text("Встроенный каталог: USDA и Open Food Facts", locale: locale))
      link("USDA FoodData Central · CC0", "https://fdc.nal.usda.gov/api-guide/")
      link("Open Food Facts", "https://world.openfoodfacts.org")
      Text("© Open Food Facts contributors")
      link("Данные: ODbL 1.0", "https://opendatacommons.org/licenses/odbl/1-0/")
      link("Фото продуктов: CC BY-SA 3.0", "https://creativecommons.org/licenses/by-sa/3.0/")
      if let url = Bundle.main.url(
        forResource: "catalog", withExtension: "json", subdirectory: "FoodCatalog")
      {
        ShareLink(item: url) {
          Label(
            L10n.text("Поделиться встроенным каталогом", locale: locale),
            systemImage: "square.and.arrow.up")
        }
      }
      if let url = Bundle.main.url(
        forResource: "LICENSE", withExtension: "txt", subdirectory: "FoodCatalog")
      {
        ShareLink(item: url) {
          Label(L10n.text("Лицензия встроенного каталога", locale: locale), systemImage: "doc.text")
        }
      }
      Text(
        L10n.text(
          "Каталог содержит выбранные продукты. Данные Open Food Facts заполняются сообществом. Проверяйте КБЖУ и единицы на упаковке.",
          locale: locale)
      )
      .foregroundStyle(.secondary)
    }.font(.caption)
  }
  @ViewBuilder private func link(_ title: String, _ address: String) -> some View {
    if let url = URL(string: address) { Link(L10n.text(title, locale: locale), destination: url) }
  }
}

/// Attribution travels with the saved product, including offline diary entries.
struct FoodProductSource: View {
  @Environment(\.locale) private var locale
  let product: FoodProduct
  var body: some View {
    if product.id.hasPrefix("recipe:") {
      Text(L10n.text("Рецепт", locale: locale)).font(.caption).foregroundStyle(.secondary)
    } else if product.id.hasPrefix("personal:") {
      Text(L10n.text("Свой продукт", locale: locale)).font(.caption).foregroundStyle(.secondary)
    }
    if let url = product.sourceURL, url.scheme == "https", url.user == nil, url.password == nil {
      if url.host == "perek.us" {
        Link(L10n.text("Данные: perek.us", locale: locale), destination: url).font(.caption)
      } else if url.host == "world.openfoodfacts.org" {
        Link("Open Food Facts · ODbL", destination: url).font(.caption)
      } else if url.host == "fdc.nal.usda.gov" {
        Link("USDA FoodData Central · CC0", destination: url).font(.caption)
      }
    }
  }
}
