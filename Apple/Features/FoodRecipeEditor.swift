import FitLifeCore
import SwiftUI

struct FoodRecipeEditor: View {
  @Environment(\.locale) private var locale
  @Environment(\.dismiss) private var dismiss
  let diary: NutritionDiaryModel
  private let workspaceID: UUID
  @State private var model: FoodRecipeEditorModel
  @State private var adding = false
  @State private var productDraft: SavedFoodProduct?
  @State private var editingIngredientID: UUID?
  init(diary: NutritionDiaryModel, recipe: FoodRecipe) {
    self.diary = diary
    workspaceID = diary.workspaceID
    _model = State(initialValue: FoodRecipeEditorModel(recipe: recipe))
  }
  var body: some View {
    Form {
      Section {
        TextField(L10n.text("Название рецепта", locale: locale), text: $model.recipe.name)
          .accessibilityIdentifier("recipeName")
        HStack {
          Text(L10n.text("Вес готового блюда, г", locale: locale))
          TextField(L10n.text("Вес готового блюда, г", locale: locale), text: $model.yieldText)
            .keyboardType(.decimalPad).multilineTextAlignment(.trailing).accessibilityIdentifier(
              "recipeYield")
        }
        HStack {
          Text(L10n.text("Число порций (необязательно)", locale: locale))
          TextField(
            L10n.text("Число порций (необязательно)", locale: locale), text: $model.countText
          )
          .keyboardType(.numberPad).multilineTextAlignment(.trailing).accessibilityIdentifier(
            "recipeServings")
        }
      } footer: {
        Text(
          L10n.text(
            "Взвесьте блюдо после приготовления. Вода и изменение веса учитываются через фактический выход; вес ингредиентов не подставляется автоматически.",
            locale: locale))
      }
      Section(L10n.text("Ингредиенты", locale: locale)) {
        ForEach($model.recipe.ingredients) { $portion in
          FoodPortionEditor(
            portion: $portion,
            editProduct: {
              editingIngredientID = portion.id
              productDraft = diary.personalVersion(of: portion.product)
            }
          ) { model.recipe.ingredients.removeAll { $0.id == portion.id } }
        }
        Button(L10n.text("Добавить продукт", locale: locale), systemImage: "plus") { adding = true }
          .accessibilityIdentifier("addRecipeIngredient")
      }
      if let recipe = try? model.validatedRecipe(), let product = try? recipe.product() {
        Section(L10n.text("На 100 г готового блюда", locale: locale)) {
          NutritionTotalValues(value: product.per100Units)
        }
        Section(L10n.text("Всего в рецепте", locale: locale)) {
          NutritionTotalValues(value: recipe.total)
        }
      }
      Section {
        TextField(L10n.text("Заметка", locale: locale), text: $model.recipe.note, axis: .vertical)
      }
      if let error = model.error { Text(L10n.text(error, locale: locale)).foregroundStyle(.red) }
    }
    .scrollDismissesKeyboard(.interactively).navigationTitle(L10n.text("Рецепт", locale: locale))
    .navigationDestination(isPresented: $adding) {
      FoodProductPicker(diary: diary) { try model.add($0) }
    }
    .sheet(item: $productDraft) { product in
      NavigationStack {
        FoodProductEditor(diary: diary, product: product) { saved, _ in
          if let editingIngredientID {
            model.replaceProduct(saved.product, portionID: editingIngredientID)
          }
        }
      }
    }
    .toolbar {
      ToolbarItem(placement: .cancellationAction) {
        Button(L10n.text("Отмена", locale: locale)) { dismiss() }
      }
      ToolbarItem(placement: .confirmationAction) {
        Button(L10n.text("Сохранить рецепт", locale: locale)) { save() }.accessibilityIdentifier(
          "saveFoodRecipe")
      }
    }
  }
  private func save() {
    guard workspaceID == diary.workspaceID else {
      dismiss()
      return
    }
    do {
      if diary.saveRecipe(try model.validatedRecipe()) {
        dismiss()
      } else {
        model.error = diary.error
      }
    } catch { model.error = error.localizedDescription }
  }
}
