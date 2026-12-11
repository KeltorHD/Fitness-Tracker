import FitLifeCore
import SwiftUI

private enum FoodLibraryEditor: Identifiable {
  case product(SavedFoodProduct)
  case recipe(FoodRecipe)
  var id: String {
    switch self {
    case .product(let product): "product_" + product.id.uuidString
    case .recipe(let recipe): "recipe_" + recipe.id.uuidString
    }
  }
}

struct FoodLibraryView: View {
  @Environment(\.locale) private var locale
  @Environment(\.dismiss) private var dismiss
  @Bindable var model: NutritionDiaryModel
  var select: ((FoodProduct) -> Void)?
  @State private var editor: FoodLibraryEditor?
  @State private var deletion: FoodLibraryEditor?
  @State private var previousPresentation = false
  var body: some View {
    List {
      if let error = model.error {
        Text(L10n.text(error, locale: locale)).foregroundStyle(.red)
        Button(L10n.text("Повторить", locale: locale)) { model.reload() }
      }
      Section(L10n.text("Мои продукты", locale: locale)) {
        if model.products.isEmpty {
          Text(L10n.text("Пока нет своих продуктов", locale: locale)).foregroundStyle(.secondary)
        }
        ForEach(model.products) { product in
          Button {
            if let select {
              select(product.product)
              dismiss()
            } else {
              editor = .product(product)
            }
          } label: {
            VStack(alignment: .leading, spacing: 5) {
              Text(product.product.name).font(.headline)
              NutritionTotalValues(value: product.product.per100Units)
              Text(
                L10n.text(
                  product.product.unit == .grams ? "На 100 г продукта" : "На 100 мл продукта",
                  locale: locale)
              ).font(.caption).foregroundStyle(.secondary)
            }
          }.buttonStyle(.plain).accessibilityIdentifier("personalFood_\(product.id)")
            .contextMenu {
              Button(L10n.text("Изменить", locale: locale)) { editor = .product(product) }
              Button(L10n.text("Удалить", locale: locale), role: .destructive) {
                deletion = .product(product)
              }
            }
        }
        Button(L10n.text("Новый продукт", locale: locale), systemImage: "plus") {
          editor = .product(
            SavedFoodProduct(product: FoodProduct(name: "", per100Units: Nutrients())))
        }.accessibilityIdentifier("newPersonalFood")
      }
      Section(L10n.text("Рецепты", locale: locale)) {
        if model.recipes.isEmpty {
          Text(L10n.text("Пока нет рецептов", locale: locale)).foregroundStyle(.secondary)
        }
        ForEach(model.recipes) { recipe in
          Button {
            if let select {
              do {
                select(try recipe.product())
                dismiss()
              } catch { model.error = error.localizedDescription }
            } else {
              editor = .recipe(recipe)
            }
          } label: {
            VStack(alignment: .leading, spacing: 5) {
              Text(recipe.name).font(.headline)
              Text(L10n.format("Выход: %@ г", recipe.yieldGrams.formatted(), locale: locale)).font(
                .caption
              ).foregroundStyle(.secondary)
            }
          }.buttonStyle(.plain).accessibilityIdentifier("foodRecipe_\(recipe.id)")
            .contextMenu {
              Button(L10n.text("Изменить", locale: locale)) { editor = .recipe(recipe) }
              Button(L10n.text("Удалить", locale: locale), role: .destructive) {
                deletion = .recipe(recipe)
              }
            }
        }
        Button(L10n.text("Новый рецепт", locale: locale), systemImage: "plus") {
          editor = .recipe(FoodRecipe())
        }
        .accessibilityIdentifier("newFoodRecipe")
      }
    }
    .navigationTitle(L10n.text("Мои продукты и рецепты", locale: locale))
    .onAppear { model.reload() }
    .onChange(of: editor?.id) { old, new in
      if old == nil, new != nil {
        previousPresentation = model.isPresenting
        model.isPresenting = true
      }
      if new == nil { model.isPresenting = previousPresentation }
    }
    .sheet(item: $editor, onDismiss: { model.isPresenting = previousPresentation }) { value in
      NavigationStack {
        switch value {
        case .product(let product): FoodProductEditor(diary: model, product: product)
        case .recipe(let recipe): FoodRecipeEditor(diary: model, recipe: recipe)
        }
      }
    }
    .confirmationDialog(
      L10n.text("Удалить из личной библиотеки? Записи дневника сохранятся.", locale: locale),
      isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } }),
      titleVisibility: .visible
    ) {
      Button(L10n.text("Удалить", locale: locale), role: .destructive) {
        switch deletion {
        case .product(let product): model.deleteProduct(product)
        case .recipe(let recipe): model.deleteRecipe(recipe)
        case nil: break
        }
        deletion = nil
      }
      Button(L10n.text("Отмена", locale: locale), role: .cancel) { deletion = nil }
    }
  }
}
