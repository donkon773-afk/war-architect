# Доказательный аудит стека авторства и интеграции Antistasi Ultimate (A3UE) в War Architect

> [!IMPORTANT]
> **Режим проведения аудита:** Read-only аудит исходного кода, схем, конфигураций, тестов и сборочных инструментов. Никакие файлы репозитория или документации не изменялись, сборка или запуск Arma 3 не инициировались.

---

## 1. Архитектурное разграничение: Antistasi A3UE vs Frontline Campaign (NeroOP)

В кодовой базе [Architect War](file:///C:/Users/Admin/Architect%20War) исторически сосуществуют **две принципиально разные сущности**, использующие слово «campaign», что в прежних отчётах вызывало путаницу:

1. **Frontline Campaign (NeroOP Frontline)**:
   - **Назначение:** Собственный генератор миссий War Architect (захват секторов, склады, конвои, фронт, кастомные магазины техники и снаряжения).
   - **Файлы реализации:** [control-center/campaign-operations.js](file:///C:/Users/Admin/Architect%20War/control-center/campaign-operations.js#L1-L32), [control-center/campaign-operations.html](file:///C:/Users/Admin/Architect%20War/control-center/campaign-operations.html), [control-center/campaign-equipment.js](file:///C:/Users/Admin/Architect%20War/control-center/campaign-equipment.js), [tools/build-campaign-operation.js](file:///C:/Users/Admin/Architect%20War/tools/build-campaign-operation.js#L1-L40), [tools/package-campaign-candidate.js](file:///C:/Users/Admin/Architect%20War/tools/package-campaign-candidate.js#L1-L13), [tools/prepare-campaign-strategic.js](file:///C:/Users/Admin/Architect%20War/tools/prepare-campaign-strategic.js#L1-L4).
   - **Принцип работы:** Генерирует с нуля полноценные файлы миссии `mission.sqm`, `description.ext`, внедряет функции `NeroOP_fnc_*`, упаковывает автономный PBO миссии вида `NeroAI_Frontline_<world>_<hash>.<world>.pbo`.
2. **Antistasi Ultimate Authoring & Integration Stack (A3UE)**:
   - **Назначение:** Подготовка конфигураций кампании, выбор карт и фракций, настройка параметров для официального мода **Antistasi Ultimate v12.0.3** (Workshop ID `3020755032`), а также внешний модуль расширения ([a3ue-extender](file:///C:/Users/Admin/Architect%20War/a3ue-extender)) и шлюз ИИ ([bridge/a3ue-*](file:///C:/Users/Admin/Architect%20War/bridge)).
   - **Файлы реализации:** [control-center/antistasi.html](file:///C:/Users/Admin/Architect%20War/control-center/antistasi.html), `control-center/antistasi-*.js`, `control-center/antistasi-*.json`, [a3ue-extender/](file:///C:/Users/Admin/Architect%20War/a3ue-extender), [bridge/a3ue-config.js](file:///C:/Users/Admin/Architect%20War/bridge/a3ue-config.js), [bridge/a3ue-protocol.js](file:///C:/Users/Admin/Architect%20War/bridge/a3ue-protocol.js), [bridge/a3ue-server.js](file:///C:/Users/Admin/Architect%20War/bridge/a3ue-server.js), [bridge/start-a3ue.js](file:///C:/Users/Admin/Architect%20War/bridge/start-a3ue.js).
   - **Принцип работы:** **НЕ генерирует и не перепаковывает PBO миссии Antistasi**. Опирается на нативный установленный `maps.pbo` мода Antistasi Ultimate, а настроенные пользователем параметры и фракции передаёт через защищённый адаптер почтового ящика INIDBI2 напрямую в нативный экран инициализации Antistasi (IDD 6000) через кнопку импорта в сетап-диалоге.

---

## 2. Сквозная трассировка пути пользователя (User Journey)

Ниже представлена детальная цепочка прохождения данных: от клика в веб-интерфейсе до поведения в Arma 3.

```mermaid
flowchart TD
    subgraph UI ["1. Веб-интерфейс Control Center"]
        UI_World["Выбор карты<br/>(antistasi.html / antistasi-world-catalog.js)"]
        UI_Source["Выбор фракций и параметров<br/>(antistasi-campaign-source.js)"]
        UI_Preset["Сборка пресета<br/>(antistasi-mission-preset-ui.js)"]
        UI_Publish["Публикация в сессию<br/>(antistasi-campaign-package-ui.js)"]
    end

    subgraph Store ["2. Хранилище черновиков и схем"]
        Store_World["antistasi-world-selection-store.js<br/>(data/antistasi/world-selection-drafts/)"]
        Store_Campaign["antistasi-campaign-draft-store.js<br/>(data/antistasi/campaign-drafts/)"]
        Store_Preset["antistasi-mission-preset-store.js<br/>(data/antistasi/mission-presets/)"]
    end

    subgraph API ["3. API и доменные сервисы"]
        API_World["antistasi-campaign-catalog.js<br/>(Проверка 67 миров и PBO-скана)"]
        API_Source["antistasi-campaign-source-catalog.js<br/>(Проверка 324 фракций и 135 параметров)"]
        API_Package["antistasi-campaign-package.js<br/>(Сборка a3aSaveDataFields)"]
        API_Preset["antistasi-mission-preset.js<br/>(Проверка конфликтов 422/409)"]
        API_Publisher["antistasi-campaign-publisher.js<br/>(Генерация INIDBI2-конверта)"]
    end

    subgraph Transport ["4. Доставка и адаптер"]
        Adapter["setup-campaign-package-adapter.js<br/>(Сериализация в SQF-литерал)"]
        INIDBI["INIDBI2 Inbox: WA_A3UE_setup_{sessionId}.ini<br/>([in] {packageId} = [...])"]
    end

    subgraph Runtime ["5. Игровой рантайм A3U (Arma 3)"]
        Extender["Extender Addon: wa_a3ue_integration.pbo"]
        Dialog["IDD 6000 Setup Dialog<br/>(fn_setupImporterDeliver.sqf)"]
        Native["A3U Native Engine: Start / Confirm<br/>(A3A_fnc_startGame)"]
        ACK["INIDBI2 Outbox: [out] {packageId} = ACK<br/>(fn_setupImporterAckServer.sqf)"]
    end

    UI_World --> Store_World
    UI_Source --> Store_Campaign
    Store_World --> API_Preset
    Store_Campaign --> API_Preset
    API_Preset --> Store_Preset
    Store_Preset --> API_Package
    API_Package --> UI_Publish
    UI_Publish --> API_Publisher
    API_Publisher --> Adapter
    Adapter --> INIDBI
    INIDBI --> Extender
    Extender --> Dialog
    Dialog --> Native
    Dialog --> ACK
    ACK --> API_Publisher
```

### Детальная спецификация этапов пути:

| Этап | Входные данные / Действие | Компоненты кода | Точные ссылки (`file:line`) | Выходные данные / Результат |
|---|---|---|---|---|
| **1. UI World Select** | Пользователь выбирает мир из каталога A3U | `antistasi.html`, `antistasi-world-catalog.js` | [control-center/antistasi.html#L41-L58](file:///C:/Users/Admin/Architect%20War/control-center/antistasi.html#L41-L58) | Запрос к `/api/antistasi-world-catalog` |
| **2. World Validate & Draft** | Валидация мира против закреплённого SHA-256 манифеста | `antistasi-campaign-catalog.js`, `antistasi-world-selection-store.js` | [control-center/antistasi-campaign-catalog.js#L77-L139](file:///C:/Users/Admin/Architect%20War/control-center/antistasi-campaign-catalog.js#L77-L139), [control-center/antistasi-world-selection-store.js#L22-L50](file:///C:/Users/Admin/Architect%20War/control-center/antistasi-world-selection-store.js#L22-L50) | Создан `antistasi-world-selection-draft` с UUID и revision |
| **3. UI Factions & Params** | Выбор 5 фракций (Occ, Inv, Reb, Riv, Civ) и числовых enum-параметров A3U | `antistasi.html`, `antistasi-campaign-source.js` | [control-center/antistasi.html#L59-L75](file:///C:/Users/Admin/Architect%20War/control-center/antistasi.html#L59-L75) | Запрос к `/api/antistasi-campaign-draft` |
| **4. Campaign Validate & Draft** | Проверка фракций и параметров по каталогу исходников v12.0.3 | `antistasi-campaign-source-catalog.js`, `antistasi-campaign-draft-store.js` | [control-center/antistasi-campaign-source-catalog.js#L31-L100](file:///C:/Users/Admin/Architect%20War/control-center/antistasi-campaign-source-catalog.js#L31-L100), [control-center/antistasi-campaign-draft-store.js#L22-L44](file:///C:/Users/Admin/Architect%20War/control-center/antistasi-campaign-draft-store.js#L22-L44) | Создан `antistasi-campaign-draft` (324 шаблона, 135 параметров) |
| **5. Preset Build & Conflict Check** | Объединение сохранённых ревизий карты и кампании в единый пресет | `antistasi-mission-preset.js`, `antistasi-mission-preset-api.js` | [control-center/antistasi-mission-preset.js#L19-L58](file:///C:/Users/Admin/Architect%20War/control-center/antistasi-mission-preset.js#L19-L58), [control-center/antistasi-mission-preset-store.js](file:///C:/Users/Admin/Architect%20War/control-center/antistasi-mission-preset-store.js) | При конфликтах (карта не подходит фракции) возврат 422; при успехе — статус `source-eligible`, `not-delivered` |
| **6. Package Generation** | Формирование нативной структуры `a3aSaveDataFields` | `antistasi-campaign-package.js` | [control-center/antistasi-campaign-package.js#L70-L148](file:///C:/Users/Admin/Architect%20War/control-center/antistasi-campaign-package.js#L70-L148) | Пакет `format: war-architect-antistasi-campaign-package-v1`, статус `validated-unapplied` |
| **7. Package Publish** | Запрос отправки в активную проверенную local-host сессию | `antistasi-campaign-publisher.js`, `antistasi-campaign-publisher-api.js` | [control-center/antistasi-campaign-publisher.js#L246-L274](file:///C:/Users/Admin/Architect%20War/control-center/antistasi-campaign-publisher.js#L246-L274), [control-center/server.js#L154-L165](file:///C:/Users/Admin/Architect%20War/control-center/server.js#L154-L165) | Проверка соответствия session ID, хешей PBO кандидата, процесса Arma |
| **8. Adapter Serialization** | Преобразование JSON-пакета в компактный SQF-литерал | `setup-campaign-package-adapter.js` | [a3ue-extender/setup-campaign-package-adapter.js#L1-L140](file:///C:/Users/Admin/Architect%20War/a3ue-extender/setup-campaign-package-adapter.js#L1-L140) | Заголовок `WA_A3UE_CAMPAIGN_SETUP_V1`, TTL $\le 600$ с, размер $\le 8192$ байт |
| **9. Atomic Inbox Write** | Запись файла почтового ящика через временный файл и жесткую ссылку | `antistasi-campaign-publisher.js` | [control-center/antistasi-campaign-publisher.js#L181-L204](file:///C:/Users/Admin/Architect%20War/control-center/antistasi-campaign-publisher.js#L181-L204) | Создан `${iniFolder}/WA_A3UE_setup_${sessionId}.ini` секция `[in]` |
| **10. In-Game Button Attach** | Обнаружение окна IDD 6000 и отрисовка кнопки импорта | `fn_setupImporterInit.sqf`, `fn_setupImporterAttachButton.sqf` | [a3ue-extender/addons/integration/functions/Setup/fn_setupImporterInit.sqf#L40-L60](file:///C:/Users/Admin/Architect%20War/a3ue-extender/addons/integration/functions/Setup/fn_setupImporterInit.sqf#L40-L60), [fn_setupImporterAttachButton.sqf](file:///C:/Users/Admin/Architect%20War/a3ue-extender/addons/integration/functions/Setup/fn_setupImporterAttachButton.sqf) | Кнопка «Импорт WA» в окне настроек A3U при включённой CBA-опции |
| **11. In-Game Claim & Delivery** | Администратор нажимает кнопку; сервер валидирует права и отдаёт пакет | `fn_setupImporterRequest.sqf`, `fn_setupImporterRequestServer.sqf`, `fn_setupImporterDeliver.sqf` | [fn_setupImporterDeliver.sqf#L58-L156](file:///C:/Users/Admin/Architect%20War/a3ue-extender/addons/integration/functions/Setup/fn_setupImporterDeliver.sqf#L58-L156) | Контролы 6204..6210, 6301 (`allValsCtrls`), 6121, 6115 заполнены; кнопка Start разблокирована |
| **12. In-Game ACK & Native Start** | Клиент отправляет подтверждение на сервер; сервер пишет в INIDBI2 `[out]` | `fn_setupImporterAckServer.sqf`, `antistasi-campaign-publisher.js` | [fn_setupImporterDeliver.sqf#L154](file:///C:/Users/Admin/Architect%20War/a3ue-extender/addons/integration/functions/Setup/fn_setupImporterDeliver.sqf#L154), [control-center/antistasi-campaign-publisher.js#L206-L244](file:///C:/Users/Admin/Architect%20War/control-center/antistasi-campaign-publisher.js#L206-L244) | Записан `WA_A3UE_SETUP_ACK_V1`; оператор вручную нажимает Start в игре |

---

## 3. Разделение поведения: код vs тесты/заглушки vs планы/ADR (Fail-Closed)

Для предотвращения ложных ожиданий необходимо чётко разграничить, что реально исполняется кодом, а что существует только в виде тестов или проектных решений:

```
┌────────────────────────────────────────────────────────────────────────────────────────┐
│ 1. РЕАЛИЗОВАНО В РАБОЧЕМ КОДЕ (PRODUCTION / EXECUTABLE CODE)                           │
├────────────────────────────────────────────────────────────────────────────────────────┤
│ • Каталогизация 67 миров A3U с верификацией PBO-скана (antistasi-campaign-catalog.js)  │
│ • Хранилище черновиков выбора карты с оптимистичной блокировкой (world-selection-store)│
│ • Каталогизация 324 шаблонов фракций и 135 enum-параметров (campaign-source-catalog)  │
│ • Сборка проверенного пакета кампании с a3aSaveDataFields (campaign-package.js)        │
│ • Сборка объединённого mission preset с выявлением конфликтов (mission-preset.js)      │
│ • Атомарная публикация пакета в INIDBI2 inbox с защитой от symlink-атак (publisher.js) │
│ • SQF-функции импорта в IDD 6000 сетап-диалога A3U (fn_setupImporter*.sqf)            │
│ • Серверный шлюз ИИ A3UE с блокировкой инстансов и пулом очередей (bridge/a3ue-*.js)   │
│ • Сборка HEMTT и байтовая верификация 4 PBO кандидата R37 (verify-a3ue-candidate.js)   │
│ • Сухой расчёт изолированной MP-сессии Stage 11 (antistasi-isolated-session-plan.js)  │
│ • Экспортер и валидатор NavGrid для карт (a3ue-extender/addons/maps/)                  │
└────────────────────────────────────┬───────────────────────────────────────────────────┘
                                     │
┌────────────────────────────────────▼───────────────────────────────────────────────────┐
│ 2. СУЩЕСТВУЕТ ТОЛЬКО В ТЕСТАХ / МОКАХ (TESTS / FIXTURES ONLY)                          │
├────────────────────────────────────────────────────────────────────────────────────────┤
│ • Тестирование доставки в setup-диалог A3U через текстовые regex (setup-importer.test) │
│ • Реестр принятых намерений ИИ (a3ue-ai-accepted-intent-ledger.test.js)                │
│ • Наблюдатель артиллерии и радаров через статические массивы (artillery-observer.test) │
│ • LM Studio completion в мостовых тестах через mock-сервер (a3ue-bridge.test.js)      │
└────────────────────────────────────┬───────────────────────────────────────────────────┘
                                     │
┌────────────────────────────────────▼───────────────────────────────────────────────────┐
│ 3. FAIL-CLOSED / DRY-RUN / ПРОЕКТНЫЕ ПЛАНЫ (НЕ ИСПОЛНЯЮТСЯ В ИГРЕ)                    │
├────────────────────────────────────────────────────────────────────────────────────────┤
│ • Огневые задачи артиллерии/ракет: fn_planFireTask.sqf (dispatchAuthorized=false)      │
│ • Серверный снапшот огня: fn_buildServerSnapshot.sqf (частичный диагностический)       │
│ • Дальние вылеты авиации: fn_planEnemyLongRangeSortie.sqf (только расчёт плана)        │
│ • Расширение зоны радаров: только пассивное наблюдение datalink (ADR 0001)             │
│ • Боевое управление ботами: запрещено перехватывать логику A3U (ADR 0001, ADR 0003)    │
│ • Запуск Antistasi из главного экрана Control Center (ссылка на несуществующую папку)  │
└────────────────────────────────────────────────────────────────────────────────────────┘
```

### Подтверждения из исходного кода:
- **Отказ от самостоятельного выстрела/удара:** В [a3ue-extender/addons/fires/functions/fn_planFireTask.sqf](file:///C:/Users/Admin/Architect%20War/a3ue-extender/addons/fires/functions/fn_planFireTask.sqf) и [ADR 0003](file:///C:/Users/Admin/Architect%20War/a3ue-extender/docs/adr/0003-fire-planner-requires-trusted-snapshot-provider.md#L20-L27) зафиксировано: планировщик возвращает `dispatchAuthorized = false`. Реальное поражение целей отключено (fail-closed), так как отсутствует доверенный серверный поставщик снапшота боеприпасов, зон запрета огня и союзников.
- **Отказ от управления авиацией и ПВО:** В [ADR 0001](file:///C:/Users/Admin/Architect%20War/a3ue-extender/docs/adr/0001-native-a3u-owns-combat-lifecycle.md#L16-L25) зафиксировано: базовый мод Antistasi Ultimate остаётся полным владельцем жизненного цикла техники, гарнизонов и радаров. Расширение выполняет только пассивный сбор телеметрии.

---

## 4. Оценка степени готовности к полному редактированию сценариев кампании

Насколько текущий стек близок к полноценному редактору сценариев Antistasi:

```
┌────────────────────────────────────────────────────────┬─────────────┬────────────────────────────────────────────────────────┐
│ Область функционала сценария                           │ Готовность  │ Текущая кодовая реализация                             │
├────────────────────────────────────────────────────────┼─────────────┼────────────────────────────────────────────────────────┤
│ 1. Выбор мира и класса миссии (67 карт A3U)            │ 100%        │ Реализован, проверен по PBO, зафиксирован в схемах     │
│ 2. Выбор фракций сторон (Occ, Inv, Reb, Civ, Riv)      │ 100%        │ 324 шаблона, фильтрация по совместимости с картами     │
│ 3. Настройка параметров кампании A3U (135 параметров)  │ 100%        │ Типизированные числовые enum из Params.hpp             │
│ 4. Объединение в версионируемый пресет миссии          │ 100%        │ Валидация конфликтов, взаимные ссылки ревизий          │
│ 5. Доставка параметров в игру (In-Game Setup Importer) │ 95%         │ Полностью закодирован; требует физической проверки     │
│ 6. Редактирование координатных заметок и NavGrid       │ 80%         │ Редактор слоев/точек, импорт/экспорт navGrid.sqf       │
│ 7. Редактирование локаций карты (города, базы, вышки)  │ 0%          │ НЕ РЕАЛИЗОВАНО (зашиты в mapInfo.hpp внутри A3U)       │
│ 8. Редактирование начальных гарнизонов и складов       │ 0%          │ НЕ РЕАЛИЗОВАНО (управляется нативным движком A3U)      │
│ 9. Генерация независимого PBO сценария Antistasi       │ 0%          │ НЕ ПРЕДУСМОТРЕНО (используется нативный maps.pbo)      │
└────────────────────────────────────────────────────────┴─────────────┴────────────────────────────────────────────────────────┘
```

### Точные пробелы (Exact Gaps):
1. **Отсутствие генератора PBO миссии для Antistasi:** В отличие от Frontline Campaign ([build-campaign-operation.js](file:///C:/Users/Admin/Architect%20War/tools/build-campaign-operation.js#L24)), для Antistasi нет генератора `mission.sqm`. Архитектура опирается исключительно на запуск готовой миссии из `maps.pbo` мода Antistasi Ultimate и динамическую инъекцию данных через сетап-диалог.
2. **Отсутствие редактирования игровых объектов карты:** Редактор карты [control-center/antistasi.html](file:///C:/Users/Admin/Architect%20War/control-center/antistasi.html#L133-L157) работает исключительно с черновиками заметок (`note`, `objective-note`, `route-note`, `risk-note`). Как прямо указано в [control-center/antistasi-a3ue-preview.js#L56-L60](file:///C:/Users/Admin/Architect%20War/control-center/antistasi-a3ue-preview.js#L56-L60), маркеры редактора не экспортируются в игру и не создают игровые объекты. Города, аэродромы, ресурсы, заводы и аванпосты A3U считываются только из нативного `mapInfo.hpp`.
3. **Отсутствие кастомизации начальных условий:** Текущая схема `antistasi-campaign-draft.schema.json` не позволяет задавать начальные очки HR, стартовые деньги повстанцев, начальный уровень агрессии оккупантов/захватчиков или состав стартового ящика снаряжения.
4. **Неактивность профиля ПВО:** Блок «Профиль радаров и ПВО противника» в [control-center/antistasi.html#L16-L32](file:///C:/Users/Admin/Architect%20War/control-center/antistasi.html#L16-L32) сохраняется в локальное хранилище [control-center/antistasi-air-defense-store.js](file:///C:/Users/Admin/Architect%20War/control-center/antistasi-air-defense-store.js), но **не включается в публикуемый пакет кампании** и не передаётся в Arma 3.

---

## 5. Безопасность идентификации, версионирования и персистентности

Система содержит многоуровневые защитные механизмы, предотвращающие порчу данных пользователя и гонки процессов:

### 1. Оптимистическая блокировка ревизий (Optimistic Concurrency Control):
- В хранилищах черновиков ([antistasi-world-selection-store.js#L84](file:///C:/Users/Admin/Architect%20War/control-center/antistasi-world-selection-store.js#L84), [antistasi-campaign-draft-store.js#L65](file:///C:/Users/Admin/Architect%20War/control-center/antistasi-campaign-draft-store.js#L65), [antistasi-mission-preset-store.js](file:///C:/Users/Admin/Architect%20War/control-center/antistasi-mission-preset-store.js), [antistasi-plan-store.js#L88](file:///C:/Users/Admin/Architect%20War/control-center/antistasi-plan-store.js#L88)) при любом сохранении проверяется текущая ревизия:
  ```javascript
  if (old && old.revision !== draft.revision) fail('Draft изменён в другом окне; перечитайте его перед сохранением.');
  ```
- Каждое успешное сохранение атомарно инкрементирует `revision` и обновляет ISO UTC метки `createdAt` и `updatedAt`.

### 2. Долговечная атомарная запись на диск (Durable Writes):
- Модуль [control-center/durable.js](file:///C:/Users/Admin/Architect%20War/control-center/durable.js) выполняет запись в промежуточный временный файл с последующим принудительным сбросом буферов (`fsync`) и атомарным переименованием (`rename`). Это исключает появление полузаписанных файлов при сбое питания или падении процесса.
- Повреждённые JSON-файлы не приводят к отказу всего списка: хранилища изолируют ошибки парсинга конкретных файлов.

### 3. Изоляция от активных кампаний и Workshop-файлов:
- Пресеты и черновики сохраняются в подкаталогах `control-center/data/antistasi/` под уникальными UUIDv4. Они **физически не могут перезаписать** нативные файлы сохранений Antistasi (хранящиеся в профиле пользователя `vars.Arma3Profile` или в INIDBI2-папках `Antistasi*`).
- При публикации пакета кампании через [antistasi-campaign-publisher.js#L181-L204](file:///C:/Users/Admin/Architect%20War/control-center/antistasi-campaign-publisher.js#L181-L204) создание файла почтового ящика выполняется строго через `io.linkSync(temp, file)`. Жесткая ссылка на уровне NTFS гарантирует, что существующий файл сессии не будет перезаписан (`EEXIST` вызывает ошибку 409).

### 4. Защита от атак по путям (Reparse-Point & Path Traversal Guards):
- В функциях `loadSetupConfig` и `rejectLinkedPath` ([control-center/antistasi-campaign-publisher.js#L56-L70](file:///C:/Users/Admin/Architect%20War/control-center/antistasi-campaign-publisher.js#L56-L70)) реализован цикл проверки каждого родительского каталога пути через `fs.lstatSync`. Любые символические ссылки, точки соединения (junction points) и относительные переходы (`..`) немедленно прерывают операцию.

### 5. Защита одноразовых пакетов (One-Shot Nonce & Replay Prevention):
- Каждый пакет снабжён временем жизни $TTL \le 600$ секунд ([antistasi-campaign-publisher.js#L22](file:///C:/Users/Admin/Architect%20War/control-center/antistasi-campaign-publisher.js#L22)).
- Серверный скрипт A3U [fn_setupImporterRequestServer.sqf](file:///C:/Users/Admin/Architect%20War/a3ue-extender/addons/integration/functions/Setup/fn_setupImporterRequestServer.sqf) перед выдачей пакета клиенту сохраняет его ID в постоянный массив `consumedPackageIds` и удаляет входящий ключ из секции `[in]`. Повторная доставка того же UUID невозможна.

---

## 6. Поддерживаемые поверхности интеграции с A3UE

Расширение [a3ue-extender](file:///C:/Users/Admin/Architect%20War/a3ue-extender) взаимодействует с Antistasi Ultimate через строго очерченные интерфейсы:

1. **Модульная структура CfgPatches и CfgFunctions:**
   - 4 независимых PBO: `wa_a3ue_ai.pbo` (`A3UE_ai`), `wa_a3ue_air.pbo` (`WA_A3UE_Air`), `wa_a3ue_fires.pbo` (`WA_A3UE_Fires`), `wa_a3ue_integration.pbo` (`WA_A3UE_Integration`).
   - Зависимости объявлены исключительно от `A3A_core`, `A3A_events`, `cba_settings`, `A3A_gui`.
2. **CBA Settings (Настройки CBA):**
   - Флаг активации: `WA_A3UE_setupPackageImportEnabled` (логический, по умолчанию `false`).
   - Идентификатор сессии: `WA_A3UE_setupPackageSessionId` (строка из 32 hex-символов).
3. **Интеграция в графический интерфейс (GUI Seam):**
   - Перехват диалога IDD 6000 (`findDisplay 6000`) в [fn_setupImporterInit.sqf#L43](file:///C:/Users/Admin/Architect%20War/a3ue-extender/addons/integration/functions/Setup/fn_setupImporterInit.sqf#L43).
   - Динамическое создание кнопки импорта [fn_setupImporterAttachButton.sqf](file:///C:/Users/Admin/Architect%20War/a3ue-extender/addons/integration/functions/Setup/fn_setupImporterAttachButton.sqf).
   - Программное переключение вкладок через нативные функции `["newGameCheck"] call A3A_fnc_setupLoadgameTab` и `["switchTab", ["params"]] call A3A_fnc_setupDialog`.
   - Привязка к элементам управления фракций (IDC 6204, 6206, 6202, 6208, 6210) и параметров (IDC 6301 `allValsCtrls`).
4. **Безопасность удаленного вызова (RemoteExec Boundary):**
   - Поскольку миссия Antistasi Ultimate выставляет `CfgRemoteExec` в режим `mode = 2` (разрешены любые вызовы), каждый обработчик расширения самостоятельно валидирует отправителя:
     - Проверка, что вызов пришёл с сервера: `remoteExecutedOwner == 2` ([fn_setupImporterDeliver.sqf#L3](file:///C:/Users/Admin/Architect%20War/a3ue-extender/addons/integration/functions/Setup/fn_setupImporterDeliver.sqf#L3)).
     - Проверка прав администратора сетапа: `owner _setupPlayer == _sender` и `admin owner _setupPlayer == 2` ([fn_setupImporterRequestServer.sqf](file:///C:/Users/Admin/Architect%20War/a3ue-extender/addons/integration/functions/Setup/fn_setupImporterRequestServer.sqf)).
5. **Транспорт INIDBI2:**
   - Выделенная база данных `WA_A3UE_setup_<sessionId>.ini` (секции `[in]`, `[state]`, `[out]`).
   - Полное разделение с нативными базами сохранений Antistasi.

---

## 7. Что требует обязательного физического подтверждения в игре (Game Proof Checklist)

Поскольку кандидат R37 не запускался в физической Arma 3, следующие аспекты остаются **неподтверждёнными гипотезами** и требуют ручной приёмки оператором:

- [ ] **Загрузка полного мод-листа и CfgPatches:** Успешный старт клиента и сервера Arma 3 с 4 PBO расширения (`wa_a3ue_*.pbo`) вместе с модом Antistasi Ultimate (14 PBO) и необходимыми зависимостями (CBA_A3, карты CUP/RHS). Отсутствие модальных окон об ошибках зависимостей.
- [ ] **Рендеринг кнопки в IDD 6000:** Корректное отображение кнопки «Импорт WA» в сетап-диалоге Antistasi при разных разрешениях экрана и интерфейсных масштабах (GUI scale).
- [ ] **Тайминги заполнения списков:** Проверка 10-секундного окна ожидания `waitUntil` для контрола 6301 (`allValsCtrls`). На медленных машинах или выделенных серверах динамическое создание параметров A3U может потребовать больше времени.
- [ ] **Событийная синхронизация селекторов:** Убедиться, что программный вызов `lbSetCurSel` для списков фракций и комбобоксов параметров корректно активирует нативные скрипты пересчёта A3U (`setupFactionsTab`, зависимости параметров) без рассинхронизации внутренних переменных.
- [ ] **Валидация прав администратора в MP:** Проверка условия `admin owner _setupPlayer == 2` в сценариях выделенного сервера (Dedicated Server), сервера из клиента (Listen Server) и при наличии Headless Client.
- [ ] **Файловая блокировка INIDBI2:** Проверка отсутствия ошибок доступа к `.ini`-файлу при одновременной записи ответа клиентом и опроса сервером Control Center.
- [ ] **Нативный старт кампании:** Подтверждение того, что после нажатия кнопки «Импорт WA» последующее ручное нажатие штатных кнопок «Начать» и «Подтвердить» приводит к корректному спавну штаб-квартиры (HQ) и старту кампании.

---

## 8. Выявленные конфликты устаревшей документации

В ходе аудита выявлены расхождения между текстами документации и фактическим кодом:

1. **Конфликт фокуса в передаточном документе:**
   - В [docs/CLAUDE_PROJECT_HANDOFF_RU.md](file:///C:/Users/Admin/Architect%20War/docs/CLAUDE_PROJECT_HANDOFF_RU.md#L8-L10) (датированном 26 октября 2026 г.) утверждается, что основной фокус проекта — режим BECTI, а статус Antistasi упоминается вскользь.
   - **Факт:** 28–29 октября 2026 г. был создан мощный, полностью завершённый на уровне исходников стек авторства Antistasi Ultimate (кандидат R37, 268 успешных тестов, 4 PBO расширения), подробно описанный в [a3ue-extender/docs/РАЗРАБОТКА_ANTISTASI_ПОЛНЫЙ_ЖУРНАЛ_RU.md](file:///C:/Users/Admin/Architect%20War/a3ue-extender/docs/%D0%A0%D0%90%D0%97%D0%A0%D0%90%D0%91%D0%9E%D0%A2%D0%9A%D0%90_ANTISTASI_%D0%9F%D0%9E%D0%9B%D0%9D%D0%AB%D0%99_%D0%96%D0%A3%D0%A0%D0%9D%D0%90%D0%9B_RU.md).
2. **Мёртвый путь к устаревшему Antistasi в главном загрузчике:**
   - В [control-center/core.js#L5](file:///C:/Users/Admin/Architect%20War/control-center/core.js#L5) и [control-center/launch.ps1#L5](file:///C:/Users/Admin/Architect%20War/control-center/launch.ps1#L5) сценарий `antistasi` указывает на путь:
     ```javascript
     antistasi: path.resolve(project, "..", "NeroAI_5.0-antistasi")
     ```
   - **Факт:** Папка `C:\Users\Admin\NeroAI_5.0-antistasi` **не существует на диске** (`Test-Path` возвращает `False`). Попытка запустить Antistasi через главную страницу Control Center (`index.html`) неизбежно завершится ошибкой. Актуальный рабочий интерфейс Antistasi находится по адресу `/antistasi-plan` ([control-center/antistasi.html](file:///C:/Users/Admin/Architect%20War/control-center/antistasi.html)).
3. **Смешение понятий «генератор миссии» и «сетап-адаптер»:**
   - В некоторых комментариях и ранних заметках использовались фразы «генерация миссии Antistasi».
   - **Факт:** В коде Antistasi **не генерирует миссии** и не создаёт `mission.sqm`. Он использует сетап-адаптер (`setup-campaign-package-adapter.js`) и инъекцию в существующую миссию через INIDBI2. Генерация `mission.sqm` существует только для Frontline Campaign ([tools/build-campaign-operation.js](file:///C:/Users/Admin/Architect%20War/tools/build-campaign-operation.js#L24)).

---

## 9. Итоговые выводы

1. **Степень готовности стека конфигурации чрезвычайно высока (Ready for User Testing):** Контур подготовки кампании (выбор карты, фракций, 135 параметров, сборка пресетов, оптимистичные блокировки ревизий, контроль целостности PBO, протокол адаптера и доставка в сетап-диалог) полностью реализован в коде и покрыт 268 тестами.
2. **Границы строго соблюдены (Fail-Closed):** Расширение не ломает и не подменяет нативную логику Antistasi Ultimate. Боевые контуры (артиллерия, авиация, ракеты, командование гарнизонами) намеренно оставлены в режиме dry-run / observation и не вмешиваются в бой без подтверждения.
3. **Главное техническое несоответствие:** Главный экран Control Center (`index.html`) ссылается на устаревший и отсутствующий путь `NeroAI_5.0-antistasi`, в то время как весь актуальный функционал развёрнут в `antistasi.html` и работает с `a3ue-extender`.
4. **Следующий шаг:** Переход к физической проверке оператором в Arma 3 по контрольному списку раздела 7.
