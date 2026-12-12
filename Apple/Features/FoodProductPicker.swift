import FitLifeCore
import SwiftUI

private enum FoodPickerSource: Hashable { case search, recent, favorites }

struct FoodProductPicker: View {
  @Environment(\.locale) private var locale
  @Environment(\.dismiss) private var dismiss
  @State private var model: FoodSearchModel
  @State private var searchID: UUID?
  @State private var searchOnline = false
  @State private var submittedQuery = ""
  @State private var selected: FoodProduct?
  @State private var amount = "100"
  @State private var servingKind: FoodServingKind?
  @State private var productDraft: SavedFoodProduct?
  @State private var manual = false
  @State private var error: String?
  @State private var source = FoodPickerSource.search
  @State private var scanning = false
  @State private var scannedCode: String?
  @FocusState private var queryFocused: Bool
  let diary: NutritionDiaryModel
  let add: (FoodPortion) throws -> Void
  init(
    diary: NutritionDiaryModel,
    add: @escaping (FoodPortion) throws -> Void
  ) {
    self.diary = diary
    self.add = add
    _model = State(
      initialValue: FoodSearchModel(client: diary.foodSearch, onlineClient: diary.onlineFoodSearch))
  }
  var body: some View {
    Form {
      Section {
        TextField(L10n.text("Название или штрихкод", locale: locale), text: $model.query)
          .focused($queryFocused).submitLabel(.search).onSubmit { beginSearch() }
          .accessibilityIdentifier("foodSearch")
        Button(L10n.text("Искать в базе продуктов", locale: locale)) {
          beginSearch()
        }
        .disabled(model.isLoading).accessibilityIdentifier("searchFoods")
        Button(L10n.text("Искать в интернете", locale: locale), systemImage: "globe") {
          beginSearch(online: true)
        }
        .disabled(model.isLoading).accessibilityIdentifier("searchFoodsOnline")
        Button(L10n.text("Сканировать штрихкод", locale: locale), systemImage: "barcode.viewfinder")
        {
          queryFocused = false
          scanning = true
        }.accessibilityIdentifier("scanFoodBarcode")
        Button(L10n.text("Ввести продукт вручную", locale: locale)) { manual = true }
          .accessibilityIdentifier("manualFood")
      } footer: {
        Text(
          L10n.text(
            "Поиск объединяет ваши продукты, рецепты и встроенный каталог без сети. Для дополнительных продуктов выберите «Искать в интернете».",
            locale: locale))
      }
      if let selected {
        Section(L10n.text("Порция", locale: locale)) {
          productLabel(selected)
          let favorite = diary.favorites.contains { $0.id == selected.id }
          Button(
            L10n.text(favorite ? "Убрать из избранного" : "Добавить в избранное", locale: locale),
            systemImage: favorite ? "star.fill" : "star"
          ) { diary.toggleFavorite(selected) }.accessibilityIdentifier("favoriteSelectedFood")
          if let code = FoodBarcode.normalized(selected.barcode ?? selected.id) {
            LabeledContent(L10n.text("Штрихкод", locale: locale), value: code).font(.caption)
          }
          LabeledContent(
            L10n.text("Единицы на упаковке", locale: locale),
            value: L10n.text(selected.unit.symbol, locale: locale))
          if let sizes = selected.servings, !sizes.isEmpty {
            Picker(L10n.text("Единица порции", locale: locale), selection: $servingKind) {
              Text(L10n.text(selected.unit.symbol, locale: locale)).tag(FoodServingKind?.none)
              ForEach(sizes, id: \.kind) {
                Text(L10n.text($0.kind.title, locale: locale)).tag(Optional($0.kind))
              }
            }
          }
          Button(L10n.text("Исправить продукт и КБЖУ", locale: locale)) {
            productDraft = diary.personalVersion(of: selected)
          }.accessibilityIdentifier("editSelectedFood")
          NutrientValues(value: selected.per100Units)
          FoodProductSource(product: selected)
          Text(
            L10n.format(
              selected.unit == .grams ? "%@ ккал на 100 г" : "%@ ккал на 100 мл",
              selected.per100Units.calories.formatted(), locale: locale))
          TextField(
            L10n.text(
              servingKind == nil
                ? (selected.unit == .grams ? "Масса, г" : "Объём, мл") : "Количество",
              locale: locale),
            text: $amount
          ).keyboardType(.decimalPad)
            .accessibilityIdentifier("foodGrams")
          HStack {
            ForEach(servingKind == nil ? [50, 100, 150, 200] : [1, 2, 3, 4], id: \.self) { value in
              Button(
                L10n.format(
                  servingKind == nil ? (selected.unit == .grams ? "%@ г" : "%@ мл") : "%@",
                  String(value), locale: locale)
              ) { amount = String(value) }
              .buttonStyle(.bordered).controlSize(.small)
            }
          }
          if let portion = try? FoodPortion(product: selected).settingQuantity(
            NutritionInput.number(amount), kind: servingKind)
          {
            let nutrients = portion.nutrients
            Text(L10n.text("В выбранной порции", locale: locale)).font(.headline)
            Text(
              L10n.format(
                "%@ ккал", nutrients.calories.formatted(.number.precision(.fractionLength(0...1))),
                locale: locale))
            NutrientValues(value: nutrients)
          }
          Button(L10n.text("Добавить в блюдо", locale: locale)) { finish(selected) }
            .accessibilityIdentifier("confirmProduct")
          if let url = selected.sourceURL,
            !["perek:", "off:", "usda:"].contains(where: { selected.id.hasPrefix($0) })
          {
            Link(L10n.text("Источник продукта", locale: locale), destination: url)
          }
        }
      }
      NavigationLink {
        FoodLibraryView(model: diary) { product in
          selected = product
          amount = "100"
          servingKind = nil
        }
      } label: {
        Label(L10n.text("Мои продукты и рецепты", locale: locale), systemImage: "books.vertical")
      }
      .accessibilityIdentifier("pickPersonalFood")
      Picker(L10n.text("Источник продуктов", locale: locale), selection: $source) {
        Text(L10n.text("Поиск", locale: locale)).tag(FoodPickerSource.search)
        Text(L10n.text("Недавние", locale: locale)).tag(FoodPickerSource.recent)
        Text(L10n.text("Избранное", locale: locale)).tag(FoodPickerSource.favorites)
      }.pickerStyle(.segmented).accessibilityIdentifier("foodPickerSource")
      if let error { Text(L10n.text(error, locale: locale)).foregroundStyle(.red) }
      if let error = diary.error { Text(L10n.text(error, locale: locale)).foregroundStyle(.red) }
      if source == .search {
        if model.isLoading { ProgressView() }
        if let error = model.error { Text(L10n.text(error, locale: locale)).foregroundStyle(.red) }
        if model.searched && model.results.isEmpty && model.error == nil && !model.isLoading {
          Section {
            Text(
              L10n.text(
                model.searchedOnline
                  ? "Продукты с полными КБЖУ не найдены. Попробуйте другое название или ручной ввод."
                  : "Продукты и рецепты не найдены. Попробуйте другое название, поиск в интернете или ручной ввод.",
                locale: locale))
          }
        }
        if !model.results.isEmpty {
          Section(
            L10n.text(
              model.searchedOnline ? "Результаты из интернета" : "Продукты и рецепты",
              locale: locale)
          ) {
            ForEach(model.results) { product in
              productRow(product)
            }
          }
        }
      }
      let local = source == .favorites ? diary.favorites : diary.recentProducts
      if source != .search && local.isEmpty {
        ContentUnavailableView(
          L10n.text(
            source == .favorites ? "Пока нет избранных продуктов" : "Пока нет недавних продуктов",
            locale: locale), systemImage: source == .favorites ? "star" : "clock")
      }
      if source != .search && !local.isEmpty {
        Section(
          L10n.text(
            source == .favorites ? "Избранные продукты" : "Недавние продукты", locale: locale)
        ) {
          ForEach(local) { product in
            productRow(product)
          }
        }
      }
      Section { FoodDatabaseAttribution() }
    }.scrollDismissesKeyboard(.interactively).navigationTitle(
      L10n.text("Добавить продукт", locale: locale)
    )
    .task(id: searchID) {
      if searchID != nil {
        do {
          let personal = try diary.searchableProducts()
          await model.search(
            preferRussian: locale.identifier.hasPrefix("ru"), online: searchOnline,
            personal: personal)
        } catch { self.error = error.localizedDescription }
        if !Task.isCancelled, FoodBarcode.normalized(model.query) != nil, model.results.count == 1 {
          selected = model.results.first
          amount = "100"
        }
      }
    }
    .onChange(of: model.query) {
      guard model.query != submittedQuery else { return }
      selected = nil
      searchID = nil
    }
    .onChange(of: servingKind) { amount = servingKind == nil ? "100" : "1" }
    .sheet(
      isPresented: $scanning,
      onDismiss: {
        guard let code = scannedCode else { return }
        scannedCode = nil
        model.query = code
        beginSearch()
      }
    ) {
      FoodBarcodeScanner { code in
        scannedCode = code
        scanning = false
      }
    }
    .sheet(item: $productDraft) { draft in
      NavigationStack {
        FoodProductEditor(diary: diary, product: draft) { saved, _ in
          selected = saved.product
          amount = "100"
          servingKind = nil
        }
      }
    }
    .navigationDestination(isPresented: $manual) {
      FoodProductEditor(
        diary: diary,
        product: SavedFoodProduct(
          product: FoodProduct(
            name: "", per100Units: Nutrients(), barcode: FoodBarcode.normalized(model.query))),
        includesPortion: true
      ) { _, portion in
        guard let portion else { throw NutritionError.invalidPortion }
        try add(portion)
        dismiss()
      }
    }
  }
  private func finish(_ product: FoodProduct) {
    do {
      try add(
        FoodPortion(product: product).settingQuantity(
          NutritionInput.number(amount), kind: servingKind))
      dismiss()
    } catch { self.error = error.localizedDescription }
  }
  private func beginSearch(online: Bool = false) {
    queryFocused = false
    model.clearResults()
    source = .search
    searchOnline = online
    submittedQuery = model.query
    selected = nil
    amount = "100"
    servingKind = nil
    searchID = UUID()
  }
  private func productRow(_ snapshot: FoodProduct) -> some View {
    let product = diary.currentProduct(snapshot)
    return HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 4) {
        Button {
          selected = product
          amount = "100"
          servingKind = nil
        } label: {
          productLabel(product)
        }.buttonStyle(.plain).accessibilityIdentifier("foodProduct_\(product.id)")
        FoodProductSource(product: product)
      }
      Spacer(minLength: 0)
      let favorite = diary.favorites.contains { $0.id == product.id }
      Button {
        diary.toggleFavorite(product)
      } label: {
        Image(systemName: favorite ? "star.fill" : "star").frame(minWidth: 44, minHeight: 44)
      }
      .buttonStyle(.borderless)
      .accessibilityLabel(
        L10n.text(favorite ? "Убрать из избранного" : "Добавить в избранное", locale: locale)
      )
      .accessibilityIdentifier("favoriteFood_\(product.id)")
    }
  }
  private func productLabel(_ product: FoodProduct) -> some View {
    HStack(spacing: 12) {
      AsyncImage(url: product.imageURL) { image in
        image.resizable().scaledToFit()
      } placeholder: {
        Image(systemName: "fork.knife").foregroundStyle(.secondary)
      }.frame(width: 50, height: 50).accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 4) {
        Text(product.name).foregroundStyle(.primary)
        if !product.brand.isEmpty { Text(product.brand).font(.caption).foregroundStyle(.secondary) }
      }
    }
  }
}
