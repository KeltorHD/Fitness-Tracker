import FitLifeCore
import SwiftUI

struct FoodProductEditor: View {
  @Environment(\.locale) private var locale
  @Environment(\.dismiss) private var dismiss
  let diary: NutritionDiaryModel
  let includesPortion: Bool
  let onSave: (SavedFoodProduct, FoodPortion?) throws -> Void
  private let workspaceID: UUID
  @State private var model: FoodProductEditorModel

  init(
    diary: NutritionDiaryModel, product: SavedFoodProduct, includesPortion: Bool = false,
    onSave: @escaping (SavedFoodProduct, FoodPortion?) throws -> Void = { _, _ in }
  ) {
    self.diary = diary
    self.includesPortion = includesPortion
    self.onSave = onSave
    workspaceID = diary.workspaceID
    _model = State(initialValue: FoodProductEditorModel(product: product))
  }
  var body: some View {
    Form {
      Section {
        TextField(L10n.text("Название продукта", locale: locale), text: $model.name)
          .accessibilityIdentifier("manualFoodName")
        TextField(L10n.text("Бренд", locale: locale), text: $model.brand)
        TextField(L10n.text("Штрихкод (необязательно)", locale: locale), text: $model.barcode)
          .keyboardType(.numberPad).accessibilityIdentifier("manualFoodBarcode")
        Picker(L10n.text("Единицы на упаковке", locale: locale), selection: $model.unit) {
          ForEach(FoodQuantityUnit.allCases, id: \.self) {
            Text(L10n.text($0.symbol, locale: locale)).tag($0)
          }
        }
      } footer: {
        Text(
          L10n.text(
            "Продукт сохранится в «Мои продукты». Прошлые записи дневника не изменятся. При смене г/мл укажите количество в записи заново.",
            locale: locale))
      }
      Section(
        L10n.text(model.unit == .grams ? "На 100 г продукта" : "На 100 мл продукта", locale: locale)
      ) {
        field("Калории, ккал", $model.calories, "manualCalories")
        field("Белки, г", $model.protein, "manualProtein")
        field("Жиры, г", $model.fat, "manualFat")
        field("Углеводы, г", $model.carbs, "manualCarbs")
      }
      Section {
        field(
          model.unit == .grams ? "Вес одной штуки, г" : "Объём одной штуки, мл", $model.piece,
          "foodPieceAmount")
        field(
          model.unit == .grams ? "Вес упаковки, г" : "Объём упаковки, мл", $model.pack,
          "foodPackAmount")
        field(
          model.unit == .grams ? "Вес порции, г" : "Объём порции, мл", $model.serving,
          "foodServingAmount")
      } header: {
        Text(L10n.text("Штуки, упаковки и порции", locale: locale))
      } footer: {
        Text(
          L10n.text(
            "Необязательно. Укажите значения с упаковки или измерьте сами. Пустое поле отключает эту единицу.",
            locale: locale))
      }
      if includesPortion {
        Section(L10n.text("Добавить в блюдо", locale: locale)) {
          if let product = try? model.validatedProduct().product {
            Picker(L10n.text("Единица порции", locale: locale), selection: $model.quantityKind) {
              Text(L10n.text(product.unit.symbol, locale: locale)).tag(FoodServingKind?.none)
              ForEach(product.servings ?? [], id: \.kind) {
                Text(L10n.text($0.kind.title, locale: locale)).tag(Optional($0.kind))
              }
            }
            if let portion = try? model.validatedPortion(product: product) {
              NutritionTotalValues(value: portion.nutrients)
            }
          }
          field(
            model.quantityKind == nil
              ? (model.unit == .grams ? "Масса, г" : "Объём, мл") : "Количество", $model.quantity,
            "manualGrams")
        }
      }
      Button(L10n.text(includesPortion ? "Добавить в блюдо" : "Сохранить продукт", locale: locale))
      { save() }
      .accessibilityIdentifier("saveManualFood")
      if let error = model.error { Text(L10n.text(error, locale: locale)).foregroundStyle(.red) }
    }
    .scrollDismissesKeyboard(.interactively).navigationTitle(
      L10n.text("Свой продукт", locale: locale)
    )
    .onChange(of: model.quantityKind) { model.quantity = model.quantityKind == nil ? "100" : "1" }
    .toolbar {
      ToolbarItem(placement: .cancellationAction) {
        Button(L10n.text("Отмена", locale: locale)) { dismiss() }
      }
    }
  }
  private func field(_ title: String, _ text: Binding<String>, _ identifier: String) -> some View {
    HStack {
      Text(L10n.text(title, locale: locale))
      TextField(L10n.text(title, locale: locale), text: text).keyboardType(.decimalPad)
        .multilineTextAlignment(.trailing).accessibilityIdentifier(identifier)
    }
  }
  private func save() {
    guard workspaceID == diary.workspaceID else {
      dismiss()
      return
    }
    do {
      let product = try model.validatedProduct()
      let portion = includesPortion ? try model.validatedPortion(product: product.product) : nil
      guard diary.saveProduct(product) else {
        model.error = diary.error
        return
      }
      try onSave(product, portion)
      if !includesPortion { dismiss() }
    } catch { model.error = error.localizedDescription }
  }
}
