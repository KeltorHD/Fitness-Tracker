namespace FitLife.Backend;

/// <summary>Необязательный раздел питания текущего архива FitLife v4; фотографии остаются в записях еды.</summary>
internal sealed record NutritionArchiveData
{
    /// <summary>Записи еды с историческим составом и фотографиями.</summary>
    public required List<FoodEntryData> Entries { get; init; }
    /// <summary>Отдельные приёмы воды.</summary>
    public required List<WaterEntryData> Water { get; init; }
    /// <summary>Фактические приёмы добавок.</summary>
    public required List<SupplementEntryData> Supplements { get; init; }
    /// <summary>Расписания добавок, включая настройки напоминаний.</summary>
    public required List<SupplementPlanData> Plans { get; init; }
    /// <summary>Цель и избранное; отсутствие раздела не удаляет текущие значения.</summary>
    public NutritionProfileData? Profile { get; init; }
    /// <summary>Самостоятельные личные карточки продуктов.</summary>
    public required List<SavedFoodProductData> Products { get; init; }
    /// <summary>Самостоятельные рецепты с фактическим выходом.</summary>
    public required List<FoodRecipeData> Recipes { get; init; }
}

/// <summary>Проверяет весь раздел до сохранения архива или начала переноса в журнал.</summary>
internal static class NutritionArchiveValidation
{
    /// <summary>Возвращает проверенные мутации с исходными UUID без частичного принятия повреждённого раздела.</summary>
    internal static IReadOnlyList<TrainingMutation> Mutations(NutritionArchiveData archive)
    {
        var result = new List<TrainingMutation>();
        Add(archive.Entries, 10_000, TrainingKinds.FoodEntry, x => x.Id);
        Add(archive.Water, 50_000, TrainingKinds.WaterEntry, x => x.Id);
        Add(archive.Supplements, 50_000, TrainingKinds.SupplementEntry, x => x.Id);
        Add(archive.Plans, 1000, TrainingKinds.SupplementPlan, x => x.Id);
        Add(archive.Products, 10_000, TrainingKinds.SavedFoodProduct, x => x.Id);
        Add(archive.Recipes, 1000, TrainingKinds.FoodRecipe, x => x.Id);
        if (archive.Profile is { } profile)
            Add(new[] { profile }, 1, TrainingKinds.NutritionProfile, x => x.Id);
        return result;

        void Add<T>(IReadOnlyList<T>? values, int limit, string kind, Func<T, Guid> identifier) where T : class
        {
            if (values is null || values.Count > limit) throw new TrainingException(400, "invalid_training_data");
            var ids = new HashSet<Guid>();
            foreach (var value in values)
            {
                if (value is null || !ids.Add(identifier(value))) throw new TrainingException(400, "invalid_training_data");
                var id = identifier(value);
                var canonical = NutritionValidation.Canonical(kind, id, TrainingJson.Element(value));
                result.Add(new TrainingMutation { Kind = kind, Id = id, BaseRevision = 0, Deleted = false, Value = canonical });
            }
        }
    }
}
