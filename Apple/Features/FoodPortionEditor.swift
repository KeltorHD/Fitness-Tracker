import FitLifeCore
import SwiftUI

struct FoodPortionEditor: View {
  @Environment(\.locale) private var locale
  @Binding var portion: FoodPortion
  @State private var text: String
  var editProduct: (() -> Void)?
  let remove: () -> Void

  init(
    portion: Binding<FoodPortion>, editProduct: (() -> Void)? = nil, remove: @escaping () -> Void
  ) {
    _portion = portion
    self.editProduct = editProduct
    self.remove = remove
    _text = State(
      initialValue: portion.wrappedValue.quantity.isFinite
        ? portion.wrappedValue.quantity.formatted(.number.grouping(.never)) : "")
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(portion.product.name).font(.headline)
      if let sizes = portion.product.servings, !sizes.isEmpty {
        Picker(
          L10n.text("Единица порции", locale: locale),
          selection: Binding(
            get: { portion.servingKind },
            set: { kind in
              portion.servingKind = kind
              text =
                portion.quantity.isFinite
                ? portion.quantity.formatted(.number.grouping(.never)) : ""
            })
        ) {
          Text(L10n.text(portion.product.unit.symbol, locale: locale)).tag(FoodServingKind?.none)
          ForEach(sizes, id: \.kind) { size in
            Text(L10n.text(size.kind.title, locale: locale)).tag(Optional(size.kind))
          }
        }
      }
      HStack {
        let title =
          portion.servingKind == nil
          ? (portion.product.unit == .grams ? "Масса, г" : "Объём, мл") : "Количество"
        Text(L10n.text(title, locale: locale))
        TextField(
          L10n.text(title, locale: locale),
          text: Binding(
            get: { text },
            set: { value in
              text = value
              do {
                portion = try portion.settingQuantity(
                  NutritionInput.number(value), kind: portion.servingKind)
              } catch { portion.amount = .nan }
            })
        )
        .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
      }
      if (try? portion.validate()) != nil {
        if portion.servingKind != nil {
          Text(
            portion.amount.formatted(.number.precision(.fractionLength(0...2))) + " "
              + L10n.text(portion.product.unit.symbol, locale: locale)
          )
          .font(.caption).foregroundStyle(.secondary)
        }
        NutritionTotalValues(value: portion.nutrients)
      } else {
        Text(
          L10n.text(
            "Укажите количество. Вес или объём записи должен быть больше нуля и не больше 10 000.",
            locale: locale)
        )
        .font(.caption).foregroundStyle(.red)
      }
      FoodProductSource(product: portion.product)
      if let editProduct {
        Button(L10n.text("Исправить продукт и КБЖУ", locale: locale), action: editProduct).font(
          .caption
        )
        .accessibilityIdentifier("editPortionProduct_\(portion.id)")
      }
      Button(L10n.text("Убрать продукт", locale: locale), role: .destructive, action: remove).font(
        .caption)
    }
    .onChange(of: portion.product) {
      text = portion.quantity.isFinite ? portion.quantity.formatted(.number.grouping(.never)) : ""
    }
  }
}

struct NutritionTotalValues: View {
  @Environment(\.locale) private var locale
  let value: Nutrients
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(
        L10n.format(
          "%@ ккал", value.calories.formatted(.number.precision(.fractionLength(0...1))),
          locale: locale)
      )
      .font(.headline).monospacedDigit()
      NutrientValues(value: value)
    }
  }
}
