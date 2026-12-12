# FitLife: первая сборка на macOS

В исправлении от 2026-12-12 устранены затенение `error` в FoodProductPicker и захват MainActor-свойства `locale` в PhotosPicker. Если сборка Apple Swift 6.4.2 падала с `Querying VarDecl's type before type-checking parent stmt`, обновите исходники и повторите сборку прежней схемы. Список файлов в присланном логе уже включает новые исходники; ошибка исправляется в Swift-коде, без изменения deployment target или отключения concurrency. Повторный запуск с Apple SDK остаётся в [чек-листе](docs/XCODE_VALIDATION.md).

После единого поиска и архива питания выполните `xcodegen generate`: добавлен `ArchiveContracts.swift`, общие значения импорта/экспорта отделены от Apple Transferable. Проверьте поиск собственных продуктов/рецептов вместе с каталогом и «Питание → Импорт и экспорт питания». Запустите новые `ArchiveTransferTests`, `AppStoreTests/testDemoNutritionImportAndExportShareWorkspaceWithoutChangingPersonalData` и `FitLifeUITests/testNutritionOpensArchiveTransferWithNutritionExportSelected`, затем системные file providers/Share Sheet и восстановление на двух устройствах по [чек-листу](docs/XCODE_VALIDATION.md#единый-поиск-и-архив-питания--2026-12-11). Обновите Backend для полного переноса нового раздела v4; новых capabilities, ключей или EF-миграций нет. Linux не проверяет SwiftData, NSFileCoordinator, Transferable и SwiftUI с Apple SDK.

После добавления личных продуктов и рецептов выполните `xcodegen generate`: новые редакторы и библиотека входят в существующий iOS target. Сначала обновите Backend с миграцией `AddFoodRecipesAndServingSizes`. Запустите `NutritionTests/testPersonalFoodAndRecipePersistWithoutMutatingMealHistoryAcrossAccounts` и `FitLifeUITests/testRecipeFromMealSurvivesCancellingMealDraft`, затем проверьте исправление КБЖУ, г/мл и явные размеры штуки/упаковки/порции, рецепт с фактическим выходом и синхронизацию двух устройств по [чек-листу](docs/XCODE_VALIDATION.md#личные-продукты-рецепты-и-порции--2026-12-11). Новых capabilities/ключей нет. SwiftUI/SwiftData SDK и UI этих изменений на Linux не проверялись.

После добавления встроенного каталога продуктов выполните `python3 scripts/import-food-catalog.py --verify` и `xcodegen generate`. Проверьте `Resources/FoodCatalog` в resources только iOS app, запустите `testFoodCatalogIsBundledWithTheAppAndSearchesWithoutHTTP` и `testDiaryCanLogBundledFoodWithoutOnlineSearch`. На устройстве отключите сеть: поиск названий/штрихкодов и сохранение блюда должны работать; отдельный онлайн-поиск должен показывать понятную ошибку. Проверьте RU/EN, источник USDA/OFF и ShareLink каталога/лицензии. Apple SDK и UI на Linux не проверяются. Подготовка данных не требует запуска PostgreSQL или новых ключей.

Для проверки аутентификации и автоматической синхронизации выполните `xcodegen generate`, добавьте HTTPS-адреса серверов в существующий `Config/Local.xcconfig` по [SERVER.md](docs/SERVER.md) и запустите `AccountSessionTests`, `PersistenceTests` и `AccountTrainingUITests`. Для бесплатной `FitLife Personal` согласуйте `FITLIFE_AUTH_CALLBACK_SCHEME` на Mac и `IOS_PERSONAL_CALLBACK_SCHEME` на сервере по [инструкции Personal Team](docs/SERVER.md#вход-для-бесплатной-personal-team): эта сборка использует отдельный URL-scheme callback с PKCE, без Associated Domains. Полная схема сохраняет HTTPS callback. Реальные provider flows требуют настройки Auth Server и кабинетов Google/Apple/Яндекс; наличие исходников не означает проверки входа на устройстве. Без серверных адресов приложение продолжает работать локально. Для этой функции не создавайте новые App ID: прежние signing/callback настройки сохраняются. Обновите телефон и часы; проверьте автоматический обмен и конфликты на двух устройствах по [TRAINING_SYNC.md](docs/TRAINING_SYNC.md).

Для FitLife выполните `git pull --ff-only`, обновите Config/Local.xcconfig по текущему примеру с FITLIFE_* и запустите `xcodegen generate`. Откройте **FitLife.xcodeproj**, выберите **FitLife Personal** и настройте Team/зарегистрированные identifiers. Прежние aliases, хранилища и архивы автоматически не переносятся. [Текущие контракты](docs/RENAME.md).

После добавления питания повторите `xcodegen generate`: новые файлы входят только в основной iOS target. Запустите `NutritionTests` и `testDiaryCanLogManualFoodWithoutNetwork`, затем проверьте PhotosPicker и запись с фото в SwiftData/CloudKit по [чек-листу](docs/XCODE_VALIDATION.md). На Linux эти Apple-сценарии не выполнялись. Дополнительные ключи API и разрешения медиатеки для системного выбора фото не требуются.

После объединения дневников снова выполните `xcodegen generate`: добавлены `FoodBarcodeScanner.swift` и `NutritionToolsView.swift`. В «Дневнике» проверьте свайп между тренировками и питанием, общую дату, ручное добавление/избранное, воду и копирование дня. Для сканера нужен поддерживаемый физический iPhone/iPad: VisionKit + разрешение камеры `NSCameraUsageDescription` (локализовано RU/EN). На Simulator/при отказе доступен ручной ввод кода; дополнительная capability камеры не требуется. Кадры сканера не сохраняются/не отправляются. Сканирование EAN-8/EAN-13, camera lifecycle и SwiftData/CloudKit round-trip новых kinds требуют Xcode/устройства.

После добавления дневника сна выполните `xcodegen generate`: добавлены AlarmKit для системного резервного сигнала и режим `alarm` для WatchKit. На iPhone откройте «Дневник → Сон», разрешите чтение сна и установите будильник; перед сном подтвердите ближайшее умное окно в FitLife на Watch. Требуются iOS 26+ и watchOS 26+ с нативным Liquid Glass. Верхняя плашка раскрывает редактирование/выключение будильников и три режима: «На iPhone», «На Apple Watch», «На всех устройствах». «На iPhone» ставит фиксированный системный сигнал без нашей Watch session; автоматическое системное дублирование на часы контролирует iOS. «Только Apple Watch» отключает телефон после подтверждения подготовки часами; после этого резерв на iPhone отсутствует. Графики поддерживают выбор фаз и ночей за неделю/месяц. Оценка движения не определяет фазу сна. Настройка, ограничения синхронизации и сценарий проверки на физических устройствах — в [SLEEP.md](docs/SLEEP.md).

## 1. Инструменты

Для живого пульса Apple Watch с watchOS 26+ обновите обе версии приложения и повторите `xcodegen generate`: Watch target использует HealthKit и `workout-processing`. После установки откройте FitLife на часах; на iPhone начните тренировку, выберите Apple Watch в «Трекере» и включите приём пульса. Разрешения запрашиваются на Watch. Сеанс другой программы «Тренировка» нужно завершить перед запуском. Измерения передаются напрямую, а не ждут синхронизации хранилища «Здоровья». [Настройка, подпись Personal Team и ограничения](docs/WATCH_HEART_RATE.md).

Установите **полный Xcode 26 или новее**, совместимый с вашей версией macOS, с iOS 26 и watchOS 26 SDK. Одних Command Line Tools недостаточно. Версию macOS выбирайте по [таблице совместимости Xcode](https://developer.apple.com/support/xcode/). Откройте Xcode, примите лицензию и установите iPhone/watchOS Simulator runtimes через Settings → Components.

При нескольких Xcode выберите нужный:

```bash
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
xcodebuild -version
xcrun swift --version
```

Установите [Homebrew](https://brew.sh), если его ещё нет, затем:

```bash
bash scripts/setup-macos.sh
```

Скрипт проверяет ОС и Xcode, устанавливает XcodeGen при необходимости, копирует `Config/Local.xcconfig.example` в `Config/Local.xcconfig`, запускает Core build/tests и `xcodegen generate`. Он не устанавливает Xcode, не открывает приложение и не меняет учётные записи или provisioning.

Ручной вариант:

```bash
brew install xcodegen
cp Config/Local.xcconfig.example Config/Local.xcconfig  # только если файла ещё нет
swift build
swift test
xcodegen generate
open FitLife.xcodeproj
```

## 2. Идентификаторы и Signing

Для **бесплатной Personal Team** используйте схему **FitLife Personal**. Она выбирает PersonalDebug/PersonalRelease и Config/PersonalTeam.entitlements без iCloud и Push Notifications. История сохраняется в локальной SwiftData; JSON/.fitlife, Liquid Glass, HealthKit, локальные уведомления, Live Activity/Dynamic Island, WidgetKit/App Groups и Watch сохраняются. Доступность HealthKit и App Groups для бесплатного Apple Developer account указана в [таблице Apple](https://developer.apple.com/help/account/reference/supported-capabilities-ios); фактический provisioning следует проверить на устройстве.

Схема **FitLife** сохраняет полный набор capabilities и требует подходящей команды Apple Developer Program для iCloud/Push. Это различие конфигураций сборки, платных функций внутри приложения нет.

Если Xcode сообщает `Personal development teams ... do not support Push Notifications and iCloud`:

1. Обновите репозиторий и выполните `xcodegen generate` в его корне, затем `open FitLife.xcodeproj`.
2. Выберите **FitLife Personal → ваш iPhone**.
3. Укажите Personal Team для FitLife, FitLifeWidgets и FitLifeWatch в Signing & Capabilities с Automatically manage signing.
4. Замените `com.yourcompany.fitlife` в Config/Local.xcconfig на свой уникальный FITLIFE_BUNDLE_ID, например `com.alexanderproshchenkov.fitlife`. App Group и IDs вложенных targets выводятся из него автоматически. Для сохранения Team после следующей генерации внесите реальный Team ID в DEVELOPMENT_TEAM локального файла.
5. Нажмите ⌘R. Не удаляйте capabilities из Config/App.entitlements: они используются полной схемой.

Заполните `Config/Local.xcconfig`:

```xcconfig
DEVELOPMENT_TEAM = YOURTEAMID
FITLIFE_BUNDLE_ID = com.yourcompany.fitlife
```

App Group и CloudKit ID автоматически выводятся из Bundle ID:

| Назначение | Значение |
| --- | --- |
| iPhone | `com.yourcompany.fitlife` |
| Widget extension | `com.yourcompany.fitlife.widgets` |
| Watch | `com.yourcompany.fitlife.watchkitapp` |
| App Group | `group.com.yourcompany.fitlife` |
| CloudKit container | `iCloud.com.yourcompany.fitlife` |

Укажите свою Team во всех targets, включая unit/UI tests. Оставьте Automatically manage signing. Локальная конфигурация исключена из git; секреты и provisioning profiles не коммитьте.

В Signing & Capabilities проверьте:

| Target | Capability / настройка |
| --- | --- |
| FitLife | HealthKit; iCloud → CloudKit с вашим container; App Groups с вашей группой; Push Notifications; Background Modes → Remote notifications |
| FitLifeWidgets | Та же App Group |
| FitLifeWatch | Обычный signing, companion Bundle ID совпадает с iPhone. HealthKit и workout-processing здесь не нужны: это журнал подходов без фонового сбора датчиков |

Платные сервисы требуют соответствующего членства Apple Developer и ресурсов в портале. Simulator signing обычно не нужен, но включённые entitlements могут потребовать настроить Team или отдельные profiles перед запуском на устройстве. Не удаляйте реальные capability-файлы, чтобы скрыть ошибки provisioning.

`aps-environment` задаётся через `FITLIFE_APS_ENVIRONMENT`: Debug → development, Release → production; финальные значения проверьте в подписанном архиве. Live Activities обновляются локально, не требуют ActivityKit push token. Push capability используется для системной синхронизации CloudKit.

## 3. Генерация, Simulator и первая сборка

После изменения структуры исходников, `project.yml` или переключения на ветку с другим составом файлов закройте проект в Xcode и выполните в корне репозитория:

```bash
xcodegen generate
open FitLife.xcodeproj
```

Выберите схему **FitLife Personal** для Personal Team либо **FitLife** для полной конфигурации, затем iPhone Simulator с iOS 26+ или свой iPhone. Выполните Product → Build (`⌘B`), затем Run (`⌘R`). Схемы **FitLifeWatch** и **FitLifeWidgets** предусмотрены отдельно.

CLI после установки Simulator runtimes:

```bash
xcodebuild -list -project FitLife.xcodeproj
xcodebuild -showdestinations -project FitLife.xcodeproj -scheme FitLife
# Подставьте существующий Simulator UDID из предыдущего вывода:
xcodebuild -project FitLife.xcodeproj -scheme FitLife \
  -destination 'platform=iOS Simulator,id=YOUR-SIMULATOR-UDID' build
xcodebuild -project FitLife.xcodeproj -scheme FitLife \
  -destination 'platform=iOS Simulator,id=YOUR-SIMULATOR-UDID' test
```

Не используйте Linux `swift build` как свидетельство iOS-сборки. Первая реальная компиляция может потребовать корректировок Apple SDK; внесите их в исходники или `project.yml`, затем перегенерируйте проект. Сгенерированный `.xcodeproj` не является источником конфигурации.

Разбор частых ошибок:

- **`Build input files cannot be found` после переключения ветки и `Cannot find type ... in scope`:** проверьте, что открыт проект из нужного checkout, закройте его и выполните `xcodegen generate`, затем `open FitLife.xcodeproj`. Каталог `*.xcodeproj` исключён из Git, поэтому переключение ветки не обновляет его список исходников. Например, старый проект может ссылаться на отсутствующие в выбранной ветке `NutritionToolsView.swift` / `FoodBarcodeScanner.swift` и одновременно не включать существующие `AccountSession.swift`, `AccountTrainingViewModel.swift`, `RemoteTrainingClient.swift`, `AppleServerCryptography.swift`. Генерация из актуального `project.yml` согласует состав файлов. Если Xcode продолжает показывать прежние ошибки, выполните Product → Clean Build Folder и соберите заново. Не создавайте заглушки отсутствующих файлов и не добавляйте исходники вручную в старый проект; сохраните существующий `Config/Local.xcconfig` и пользовательское хранилище.
- **`unable to type-check this expression in reasonable time` в ExerciseProgressTests:** обновите исходники через `git pull --ff-only` и повторите `swift test`. Извлечение optional, расчёт ожидаемого 1ПМ и проверка разницы теперь разделены на типизированные `Double`-выражения; допуск теста не изменён. В ExerciseLibraryTests вложенный `#require` также вынесен перед JSON encoding. Если ошибка возникла в `setup-macos.sh`, после успешных тестов повторите скрипт: при сбое `swift test` он останавливается до генерации проекта.
- **Нет GlassEffectContainer / glass styles:** проверьте выбранный Xcode, SDK и iOS/watchOS deployment target 26.0. Не заменяйте эффект blur-реализацией.
- **Swift 6 isolation / Sendable:** проверьте границы `@MainActor` и `nonisolated` в делегатах. Передавайте `Data`, строки и Core value types через `Task`, а не `ModelContext`.
- **SwiftData macro / CloudKit schema:** проверьте defaults всех полей `StoredRecord`, отсутствие unique constraints, container ID и signed entitlements. Не стирайте хранилище как первый способ исправления.
- **Watch embedding/install:** проверьте companion ID и тип watchOS application. В XcodeGen зарегистрирована [проблема embedding для некоторых Xcode 26.x](https://github.com/yonaskolb/XcodeGen/issues/1613). Сначала обновите XcodeGen и сравните с watchOS target, созданным вашим Xcode; не применяйте слепую замену путей в pbxproj.
- **Personal Team: шкала установки в приложении Watch на iPhone проходит, затем снова появляется «Установить»:** проверьте журнал установщика на iPhone. `MIInstallerErrorDomain Code=111` с текстом `authorized by a free provisioning profile ... not allowed to be installed from this source` означает отказ в установке бесплатной development-подписи через этот источник. Наличие часов в профиле и корректный deployment target этот отказ не устраняют. Для такой сборки используйте прямую установку схемы FitLifeWatch из Xcode на часы; перенос через приложение Watch не является рабочим обходом ошибки подготовки Xcode.
- **`Unable to copy dyld shared cache files` / Symbols for watchOS:** это подготовка системных символов для отладки, отдельно от компиляции приложения. Смотрите вложенную причину и журнал Xcode: HTTP 400 при загрузке символов и `Broken pipe`/RemotePairingError 1007 при копировании с устройства — разные ошибки. Apple описывает [подготовку символов через xcodebuild](https://developer.apple.com/documentation/xcode/acquiring-operating-system-symbol-information); для watchOS 10 при загрузке по версии требуется также реальная модель `-modelCode`. При ошибке developer-связи восстановите сопряжение часов с Mac через [Device Hub](https://developer.apple.com/documentation/xcode/pairing-your-devices-with-your-mac). Не разрывайте пару Watch–iPhone и не удаляйте данные приложения ради очистки ошибки Xcode. Перегенерация проекта не исправляет отказ сервера загрузки или разрыв канала отладки.
- **App Icon:** откройте оба catalogs, проверьте universal 1024×1024 для iOS/watchOS. При требованиях конкретной версии `actool` обновите Contents.json через редактор Asset Catalog и сохраните изменения.

## 4. Визуальная проверка Liquid Glass

Полный список: [XCODE_VALIDATION.md](docs/XCODE_VALIDATION.md).

Проверьте светлую/тёмную тему, Increase Contrast, Reduce Transparency, Reduce Motion, VoiceOver, Dynamic Type, landscape и iPad. На активной тренировке выполните первый подход: кнопка завершения появляется в `GlassEffectContainer` с `glassEffectID` / `matchedGeometry`. Проверьте отсутствие наложений с клавиатурой и панелью действий. Для Reduce Motion приложение не инициирует собственную morph-анимацию. Системная прозрачность остаётся под управлением Apple.

## 5. Проверка интеграций на устройстве

1. **SwiftData:** начните тренировку, заполните подход, сверните/завершите процесс, запустите снова. Убедитесь, что выполненный подход и пауза сохранены. Завершите и найдите запись в истории.
2. **HealthKit:** откройте завершённую тренировку → Экспорт в «Здоровье». Проверьте разрешение/отказ, длительность и паузы, повторный экспорт с тем же sync identifier. Калории и пульс не выдумываются и не экспортируются. Удаление из истории не удаляет запись HealthKit.
3. **CloudKit:** сначала соберите с подписанными ресурсами. Включите синхронизацию в настройках, полностью перезапустите приложение. На двух устройствах с одним Apple ID проверьте создание, изменение и удаление записей, offline → online. Система выполняет eventual sync, проверка учётной записи не является индикатором завершения. Перед распространением инициализируйте development schema при необходимости через CloudKit Console и разверните её в production; debug-only schema initialization не включено в обычный запуск.
4. **Notifications:** включите уведомления, подтвердите разрешение, выполните подход и заблокируйте iPhone. Проверьте отмену уведомления при паузе, пропуске отдыха и завершении тренировки.
5. **Live Activity / Dynamic Island:** проверьте старт, подход, активное время и отдых после блокировки, pause/resume/skip-rest кнопки, cold-launch intent, переход по UUID, восстановление после перезапуска и завершение на поддерживающем устройстве. После изменений обязательно перегенерируйте project: shared intents собираются в main app с FITLIFE_APP и в widget extension без этого флага. Поведение при выключенных Live Activities должно сохранять обычную тренировку.
6. **Widget:** включите передачу сводки, добавьте виджет, завершите тренировку. Проверьте недельную цель, смену недели, отключение передачи и скрытие чувствительных данных.
7. **Watch:** установите приложение на paired Watch. Запишите несколько подходов офлайн, перезапустите Watch app, завершите. После соединения проверьте запись на iPhone и уменьшение очереди Watch только после подтверждения сохранения. Повторная передача не создаёт дубликат. Watch не зеркалирует текущую iPhone-сессию и не собирает пульс; он ведёт отдельную тренировку «Всё тело A».

## 6. Перед публикацией

Пройдите unit/UI tests и сценарии выше, исправьте все ошибки первой компиляции, обновите [IMPLEMENTATION_STATUS.md](docs/IMPLEMENTATION_STATUS.md) и фактические результаты проверок. Подготовьте privacy policy URL, App Privacy ответы для выбранной конфигурации iCloud/HealthKit, store listing, иконки/скриншоты и production CloudKit schema. Privacy manifest в репозитории описывает отсутствие tracking/аналитики и причины использования UserDefaults; его следует сверить с итоговым архивом и фактической обработкой данных.

Репозиторий не был собран или опубликован через Xcode в Linux-сессии.

Описание фонового поведения: [BACKGROUND_AND_DYNAMIC_ISLAND.md](docs/BACKGROUND_AND_DYNAMIC_ISLAND.md).

После обновления темы Live Activity выполните `xcodegen generate`: в sources FitLifeWidgets добавлен Apple/Design/FitnessColorTheme.swift, а в Assets — светлые варианты четырёх акцентов для чёрной поверхности Island. Соберите app и extension; проверьте смену пяти тем в текущей активности, контур/размер Lock Screen, compact/minimal/expanded, Always-On и обновление недельного виджета. [Сценарии проверки](docs/XCODE_VALIDATION.md#тема-и-оформление-live-activity--dynamic-island).

## Локальная библиотека и фотографии

После `xcodegen generate` убедитесь, что `ExerciseMedia` копируется как folder reference в главный target, а `ExerciseLibrary.ru.json` и `ExerciseLibrary.en.json` включены в SPM resource bundle. Проверьте первый запуск в авиарежиме: каталог, инструкции RU/EN и обе фотографии должны работать без сети. Сценарии: [EXERCISE_LIBRARY.md](docs/EXERCISE_LIBRARY.md). PNG/SVG в `docs/previews` — макеты, не скриншоты запуска.

## Локализация RU/EN

После обновления исходников снова выполните `xcodegen generate`: String Catalogs должны быть в Resources приложения, виджетов и Watch. Xcode компилирует `.xcstrings` в языковые bundles; Linux-проверка проверяет только входные каталоги.

Если Xcode сообщает `Localizable.xcstrings:1:1 — The data couldn’t be read because it isn’t in the correct format`, сначала выполните `git status --short`. Статус `UU Resources/Localizable.xcstrings` означает неразрешённый конфликт слияния. Закройте Xcode и восстановите сгенерированный каталог из словарей переводов. Перед этим проверьте, что в `Data/Localization/Interface.en.json` и `Interface.ru.json` нет собственных неразрешённых конфликтов; переводы обеих веток должны сохраниться в этих источниках.

Выполняйте команды отдельно из корня репозитория:

```bash
cp -n Resources/Localizable.xcstrings /tmp/FitLife-catalog-conflict
python3 scripts/generate-localizations.py
git add Resources/Localizable.xcstrings
git status --short
```

Первая команда сохраняет копию конфликтного файла, генератор также воспроизводит штатный `InfoPlist.xcstrings`, а `git add` отмечает решённым только конфликт `Localizable.xcstrings`. Если резервная копия уже существует, `cp -n` её не перезаписывает. Другие конфликты разбирайте отдельно; слияние или восстановление stash этими командами не завершается. Откройте проект и повторите сборку `⌘B`. Если статус `UU` уже снят, а компилятор продолжает отклонять каталог, нужна отдельная проверка фактического файла через `xcstringstool`, а не только JSON-парсер на Linux.

В приложении откройте **Настройки → Основные → Язык приложения**. Проверьте переключение без перезапуска и после повторного запуска; «Как на устройстве» учитывает приоритет языков iOS. Запустите L10nTests, WidgetSnapshotTests и UI-тест переключения языка. Проверьте обе локали в каталоге, истории, файловых диалогах, уведомлениях, виджете и Dynamic Island; Watch использует свой системный язык. Разрешения HealthKit и системные подписи App Intents следуют системному/назначенному в iOS языку приложения. Полные сценарии: [LOCALIZATION.md](docs/LOCALIZATION.md), [XCODE_VALIDATION.md](docs/XCODE_VALIDATION.md).

## Импорт и экспорт файлов

После установки приложения проверьте **Настройки → Данные → Импорт и экспорт**: сохранить архив в `.json` и `.fitlife`, открыть его из «Файлов», подтвердить preview и повторить импорт без дублей. Проверьте export одной тренировки из меню карточки, iCloud Drive, cold launch и передачу через Share/AirDrop. Регистрация UTI находится в App-Info.plist; дополнительных entitlements для этих диалогов не требуется. Код рассчитан на iOS 26, без document APIs iOS 27. Правила формата и ограничения: [IMPORT_EXPORT.md](docs/IMPORT_EXPORT.md), сценарии: [XCODE_VALIDATION.md](docs/XCODE_VALIDATION.md).

## Mi Band / два режима трекера

После `git pull --ff-only` снова выполните `xcodegen generate`: добавлены Swift-файлы сервисов, экранов и Bluetooth purpose string. Запустите схему **FitLife Personal** на физическом iPhone. В «Настройки → Основные → Трекер» проверьте Apple «Здоровье» после синхронизации Mi Fitness; для Bluetooth сначала начните тренировку и включите **Share HR** на браслете, затем найдите пульсометр в FitLife. Права HealthKit и Bluetooth выдаются отдельно по действию пользователя. Проверьте блокировку, паузу, потерю связи и график после завершения. Сборка и соединение с Mi Band на Linux не проверялись. Полная инструкция: [MI_BAND.md](docs/MI_BAND.md), checklist: [XCODE_VALIDATION.md](docs/XCODE_VALIDATION.md).

Для **HUAWEI WATCH GT 6 Pro** в этом же разделе выберите **Модель трекера → HUAWEI WATCH GT 6 Pro**. Для истории сначала проверьте HUAWEI Health → Apple «Здоровье»; для пульса включите **HR Data Broadcasts** на часах и запустите поиск в FitLife. Отсутствие этого пункта и набор передаваемых показателей зависят от прошивки/региона. Реальное соединение с GT 6 Pro не проверялось на Linux. Полные шаги и ссылки производителя — в [MI_BAND.md](docs/MI_BAND.md).

## Демонстрационные тренировки

После обновления выполните `xcodegen generate`, чтобы включить новый `DemoDataSection.swift` в главный target. Запустите приложение и откройте **Настройки → Демонстрационные данные → Открыть демо-профиль**. Подтвердите загрузку: в дневнике должны появиться 24 тренировки, в каталоге — три демо-плана, на экранах — баннер вымышленных данных. Проверьте перезагрузку набора и **Вернуться к моим данным**; личные записи должны оставаться прежними. При активной личной тренировке вход недоступен.

Запустите новые сценарии в `AppStoreTests` и `FitLifeUITests`. Проверьте, что демо не экспортируется в «Здоровье», не пишет пульс и не заменяет сводку виджета. Эти Apple-тесты и реальный интерфейс на Linux не проверены. [Поведение демо-профиля](docs/DEMO_DATA.md), [полный checklist](docs/XCODE_VALIDATION.md).

## Графики по упражнениям

После обновления снова выполните `xcodegen generate`: добавлены `ExerciseProgressView.swift` и `ExerciseProgressViewModel.swift`. В **Результаты → Прогресс по упражнениям** проверьте пять показателей, выбор упражнения и периода, а также выбор точки на графике. Для просмотра истории конкретного упражнения откройте **Прогресс упражнения** в активной или завершённой тренировке. В последнем случае должна выделяться её точка; текущая незавершённая сессия не учитывается.

Для заполненного примера используйте демо-профиль. Запустите обновлённые PresentationModelTests и три новых UI-сценария графиков. Проверьте кг/фунты, RU/EN, VoiceOver, один отсчёт, bodyweight, отсутствие подходящего 1ПМ и навигацию назад без изменения тренировки. Linux выполнил Core и Foundation-проверки, но не компилировал SwiftUI/Charts с Apple SDK. [Правила и формулы](docs/EXERCISE_PROGRESS.md), [сценарии](docs/XCODE_VALIDATION.md).

## Календарь результатов и фиксация веса

Обновите репозиторий и выполните `xcodegen generate`: добавлены BodyWeightCard/Editor/HistoryView/ViewModel и адаптивный asset ResultsSurface. На «Результатах» проверьте крупные круглые даты календаря без многоточий, меню «История → …», нейтральные карточки и контурные tabs. Сравните с предоставленным образцом на том же iPhone; Linux не проверяет фактическую геометрию SwiftUI.

В **Результаты → Весы → Записать** сохраните вес и проверьте историю/изменение, затем укажите вес в активной и завершённой тренировке. После завершения её значение должно появиться в общей истории, повтор тренировки начинается без веса. Проверьте точку/запятую, кг/фунты, исправление, удаление, ошибки сохранения, demo reset/exit и рестарт с личным SwiftData store. Текущий архив FitLife v4 включает взвешивания; прежние версии и JSON без оболочки отклоняются. Новых capabilities нет.

Запустите новые AppStoreTests/PersistenceTests и три UI-сценария веса/меню месяца. Проверьте CloudKit на двух устройствах при включённой синхронизации и повторный Watch outbox без потери веса, изменённого на iPhone. [Правила](docs/BODY_WEIGHT.md), [полный checklist](docs/XCODE_VALIDATION.md).

## CSV из FitSession

После обновления выполните `xcodegen generate`: в Info.plist добавлена регистрация системного CSV document type. На iPhone откройте **Настройки → Данные → Импорт и экспорт → Выбрать файл**, выберите первый CSV, проверьте часовой пояс/сводку и подтвердите импорт; затем повторите со вторым файлом. Те же CSV можно открыть из «Файлов» через FitLife. До подтверждения данные не должны меняться, повторный импорт не создаёт копии.

Проверьте множители веса, нулевые/пропущенные подходы, заметки и прочерк вместо неизвестной длительности. HealthKit export без длительности недоступен. JSON-экспорт использует только текущий архив FitLife v4 и переносит эти поля. Запустите новый ArchiveTransferTests CSV flow и AppStoreTests для HealthKit guard. Linux проверил оба пользовательских CSV целиком и Core; picker, file providers, signing и Apple UI требуют Xcode. [Правила и границы](docs/CSV_IMPORT.md).

## AirPods Pro 3: первая проверка на iPhone

После обновления выполните `xcodegen generate`: новые services/views включаются через существующие source directories. Дополнительных background modes или entitlements не добавлено. Проверьте HealthKit и signing в выбранной Personal/full конфигурации, компиляцию AirPodsHeartRateService с Swift 6 и обновлённые RU/EN usage strings. Simulator подходит для интерфейса, но не подтверждает приём с датчика.

На iPhone с iOS 26+ подключите AirPods Pro 3, наденьте их и включите измерение пульса в настройках iOS. FitLife → Настройки → Трекер → AirPods Pro 3 → Apple «Здоровье». Начните тренировку и нажмите «Включить приём пульса». Разрешите чтение пульса/тренировок и запись тренировок. Запись HKWorkout остаётся отдельным экспортом, временный builder отбрасывается. Самими HR samples в Health управляет iOS.

Проверьте реальное измерение, паузу/продолжение, блокировку, снятие наушников, выключение разрешений, смену профиля, завершение и повторное включение. После остановки не должно появляться автоматически сохранённой HKWorkout; явный экспорт завершённого журнала создаёт её один раз. При подключённых Watch система выбирает источник, поэтому пульс не помечается как доказанно полученный только с AirPods. Полный список: [AirPods checklist](docs/XCODE_VALIDATION.md#airpods-pro-3--живой-пульс-healthkit).

## Проверка новых карточек тренировки и упражнения

После обновления выполните `git pull --ff-only` и `xcodegen generate` на машине с Xcode: прежний `Apple/Design/PullDownToDismiss.swift` удалён. Тренировка и упражнение теперь используют нативное интерактивное закрытие sheet; упражнение открывается вложенным sheet со своим NavigationStack. `.refreshable` находится только на ленте дневника, внутри границы представления окон. Проверьте отсутствие spinner, закрытие текущего уровня, технику/прогресс и восстановление сессии по [checklist](docs/XCODE_VALIDATION.md). В карточке месяцев движется только календарь внутри неподвижной поверхности и сводки.

Выполните `xcodegen generate`, затем обычную сборку/тесты iOS-схемы. Из активной тренировки и истории нажмите строку упражнения: должна открыться карточка подходов. Проверьте ввод веса/повторов, сохранение через ✓, добавление, паузу/продолжение и стрелки. Завершение доступно отдельной кнопкой; история не позволяет выполнять подходы. Ссылки техники/прогресса должны восстанавливать navigation bar и стандартный возврат. Проверьте клавиатуру, узкий экран, AX Dynamic Type, ошибки сохранения и кг/фунты. Сравните с локальными IMG_1612/1613 и [превью](docs/previews/workout-flow.png); сами превью не подтверждают layout SwiftUI или Liquid Glass.

## Проверка разминки и дропсетов

После обновления выполните xcodegen generate и сборку iOS/Watch/widgets. Новых entitlements и физической SwiftData schema migration нет: новые поля optional в JSON aggregates. В карточке упражнения выберите pending set, укажите положительный вес и откройте ⋯ → Сделать дропсетом; добавьте второй drop. Выполните этапы, проверьте отсутствие отдыха между ними, запуск отдыха после последнего, сохранение, графики и новый экспорт v4. В отдельном подходе включите «Разминочный подход» и проверьте метку и исключение из рабочего объёма. Запустите новые PersistenceTests и testWarmupAndDropStagesCanBeConfiguredBeforeCompletion; Linux их не исполняет. [Сценарии](docs/DROP_SETS.md).

## Пульс и шаги

Для новых графиков пульса и шагов после `git pull --ff-only` выполните `xcodegen generate`: добавлены HealthChartsView/HealthChartsViewModel и Core-модели. Соберите iOS app/tests с Swift 6 strict concurrency; проверьте HealthMetricsReader (statistics collection и async anchored queries). Новых entitlements и записей пользовательского store нет. В **Результаты → Пульс и шаги** включите opt-in и разрешите чтение пульса/шагов. Проверьте историю и текущий пульс с реальными источниками, отказ, пустые данные, DST, отмену подписки в фоне и восстановление. Прямая sensor session Apple Watch не добавлена: измерения читаются из HealthKit с возможной задержкой. [Полный checklist](docs/XCODE_VALIDATION.md#пульс-и-шаги-история-и-foreground-обновления), [правила и ограничения](docs/MI_BAND.md#графики-и-обновления-пульса). Linux не проверяет SDK types, native permission UI и реальные датчики.

## Проверка цифрового ввода по IMG_1614

После xcodegen generate проверьте сборку WorkoutNumberPad и новые numeric buttons. В активном упражнении нажмите вес/повторы: откроется нижняя панель, первое число заменяет прежнее; › идёт по незавершённым полям, ↓= копирует только подходящие будущие поля, кнопка клавиатуры закрывает её. Проверить десятичную запятую/точку, long-press удаления, аппаратные цифры/Backspace/Return/Escape, позицию поля после inset и AX/landscape/iPad. Поля теперь являются accessibility buttons, UI tests обновлены соответствующим образом. Реальное SDK-поведение, touch/scroll и shortcuts не проверялись на Linux. [Сценарии](docs/NUMBER_ENTRY.md).

## Полный каталог упражнений

После обновления выполните xcodegen generate: в iOS folder resource ExerciseMedia теперь 1746 оригинальных фото и 11 готовых ИИ-анимаций. Убедитесь, что Watch/widgets не копируют медиаресурсы. Выполните сценарии полного каталога, анимаций и схемы тела из docs/XCODE_VALIDATION.md. Linux-проверки не подтверждают компиляцию SwiftUI или воспроизведение. Генерация новых GIF остановлена.

## Пульс на экране блокировки и в Dynamic Island

Обновите проект через xcodegen generate и соберите app/widgets. WorkoutLiveState теперь содержит optional HeartRateReading, совместимый со старыми ActivityKit payloads. На реальном iPhone проверьте все размеры Island, lock screen, свежесть и system staleDate, pause/resume/skip и отсутствие фонового создания activity. Источники и их ограничения — в docs/XCODE_VALIDATION.md. Новых capabilities/permissions нет; фоновые обновления не гарантируются вне существующей доставки измерений.

## Цветовые темы

После обновления выполните `xcodegen generate`: добавлен `Apple/Design/FitnessColorTheme.swift`. Настройки → «Цветовая тема» предлагает Индиго, Океан, Лес, Роза и Янтарь; выбор сохраняется отдельно от Авто/Светлая/Тёмная и применяется без перезапуска. Проверьте все темы с iOS SDK в обеих схемах отображения и Increase Contrast, сохранение навигации/активной сессии и testColorThemeSwitchingKeepsActiveWorkoutAndPersistsChoice. Watch/widgets/Live Activity пока используют базовый индиго. [Сценарии](docs/XCODE_VALIDATION.md#цветовые-темы-приложения).

## Выбор отдельных мышц

После обновления выполните `xcodegen generate`: добавлен `Apple/Features/MuscleSelectionView.swift`, а SPM Core содержит `ExerciseMuscles.swift`. Каталог и шаблоны теперь используют 17 конкретных мышц из локальной free-exercise-db: целая группа либо отдельные мышцы, с частичным состоянием. Фильтрация учитывает основные мышцы; вспомогательные показаны в технике. Существующие muscleGroups и exercise IDs сохранены, новое поле шаблона muscles при отсутствии читается как пустое. Сборка iOS и тесты взаимодействия требуют Apple SDK. [Проверки](docs/XCODE_VALIDATION.md#группы-и-конкретные-мышцы-библиотеки).

## Карточки упражнений и свайпы удаления

После обновления выполните `xcodegen generate`: добавлен `Apple/Features/TemplateExerciseCard.swift`. Карточки в шаблоне объединяют заголовок, краткие сведения и технику; редактор поддерживает минус и свайп влево. Списки шаблонов/дневника используют нативный List для свайпов iOS 26; возможности swipeActionsContainer из iOS 27 не используются. Пересоберите app/tests и проверьте жесты/отмену/подтверждение, прокрутку и новые UI tests. [Сценарии](docs/XCODE_VALIDATION.md#карточки-упражнений-и-удаление-свайпом).

## Обновлённая шторка старта

В этом обновлении изменены только существующие исходники: если Xcode-проект был сгенерирован после предыдущих добавлений файлов, повторять `xcodegen generate` не нужно. Достаточно pull и сборки ⌘B/запуска ⌘R. Кнопки общего старта теперь открывают полноразмерный выбор шаблонов с поиском и фильтрами; «Без шаблона» закреплено компактно сверху. Тема по умолчанию — зелёный «Лес», явно выбранная тема сохраняется. [Сценарии проверки](docs/XCODE_VALIDATION.md#старт-с-приоритетом-шаблонов-поиск-и-фильтры).

Для HTTPS callback используйте полную схему `FitLife` с Associated Domains `webcredentials:$(FITLIFE_AUTH_DOMAIN)`, настоящим App ID Prefix.Bundle ID и соответствующим provisioning. Пример host — `auth.example.com`; реальный `FITLIFE_AUTH_DOMAIN` и HTTPS URL задайте в игнорируемом `Config/Local.xcconfig`. Задайте `IOS_APP_IDENTIFIER` на Auth Server и проверьте AASA по [SERVER.md](docs/SERVER.md#привязка-https-callback-к-ios). Пока Apple ID не зарегистрирован, возврат на iPhone не считается настроенным. Personal Team схема сохраняет прежние entitlements и использует отдельный private-use callback с PKCE по инструкции в SERVER.md.

## Источники здоровья

Настройка прямого Mi Fitness cloud, callback, разрешения, миграция Authentication и границы проверок описаны в [HEALTH_PROVIDERS.md](docs/HEALTH_PROVIDERS.md).

При проверке Apple Health server sync включите передачу на одном iPhone, проверьте чтение на втором устройстве, явное удаление записи, offline/retry, переключение аккаунта и отмену при уходе в фон. Сверьте шаги/калории с HealthKit и проверьте разрешения отдельных типов. Linux-проверки используют fakes и не подтверждают SDK/runtime HealthKit.

Apple Health и Mi Fitness теперь можно использовать одновременно: в «Источники здоровья» выберите основной источник отдельно для каждого показателя и нажмите «Прочитать показатели». Проверьте смешанный сон/шаги Mi Fitness с пульсом/весом Apple Health, частичный отказ, сохранение предпочтений и источник импорта пульса. Для этого изменения обновление Backend и новая миграция не требуются; [сценарии Xcode](docs/XCODE_VALIDATION.md#два-источника-здоровья-и-выбор-по-показателям--2026-11-13).

Нижнее меню теперь закрывает вложенные экраны при любом нажатии, включая повторный выбор текущего раздела. Новых файлов/targets нет: достаточно обновить исходники и пересобрать приложение. Запустите два новых UI-сценария переходов и XCTest сохранности активной тренировки/закрытия архива по [чек-листу](docs/XCODE_VALIDATION.md#нижнее-меню-закрытие-экранов-и-переход-к-началу-раздела--2026-11-13).

Для ветки с приёмом добавок выполните `xcodegen generate`: новые исходники расписаний и notifications входят в существующий app target. Сначала обновите Backend с миграцией `AddNutritionAndSupplementSchedules`. Проверьте фактический приём и состав, расписание, запрос разрешения уведомлений, доставку при закрытом приложении, изменения со второго устройства, account/demo isolation и перенос локальных записей по [чек-листу](docs/XCODE_VALIDATION.md#бады-и-спортивное-питание--2026-11-13). Signing/capabilities не меняются. Linux parser/portable tests не заменяют сборку SwiftUI/SwiftData/UserNotifications с Apple SDK.
