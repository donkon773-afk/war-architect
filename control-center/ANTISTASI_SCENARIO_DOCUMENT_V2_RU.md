# Antistasi ScenarioDocument v2 (A19, этапы 1–3)

Дата: 2026-10-30. Статус: реализация и сквозная интеграция в исходниках Control Center, проверены только автоматическими тестами. Control Center, Arma и игра не запускались, Workshop/PBO не менялись. **Игровая готовность не подтверждена** — для этого нужна приёмка в Arma runtime.

## Что работает (этап 2, интеграция)

- Редактор в `antistasi.html` (`/antistasi-plan`, раздел «Сценарий Antistasi · ScenarioDocument v2») подключён к серверу через один обработчик `handleRoute` в `antistasi-scenario-document-api.js`; `server.js` только передаёт ему запросы.
- Создание, открытие, правка, **проверка без сохранения**, сохранение с контролем ревизии, импорт старых записей, компиляция с preflight и предпросмотр выгрузки v1 — всё через реальные маршруты, без заглушек.
- Несохранённые правки защищены: «Новый документ», «Открыть» и «Импортировать» спрашивают подтверждение; при конфликте ревизий (409) правки остаются на экране, файл на диске не меняется.
- Строка «Папка NeroAI 5.0 [Antistasi]» показывает найденную папку, источник пути, число модов в списке запуска или причину блокировки; если путь сменился после старта панели — просит перезапустить панель.
- Таблица «Статусы всех карт реестра» строится из динамического реестра Antigravity: у каждой карты ровно один статус — «Штатная A3U · доступна», «Помечена штатной, но понижена», «Расширение War Architect · runtime не реализован», «Заблокирована · нужен источник». Есть фильтр по статусу. Для выбранной карты выводятся terrainId, missionClass, статусы mapInfo/navGrid, моды из реестра, блокеры и причины.
- Мод-лок понимает формат реестра A20: моды задаются Workshop ID (`workshopId`, `modName`; `id` необязателен). Workshop ID сопоставляется с папкой: известные базовые (`3020755032` → `@Antistasi Ultimate - Mod`, `450814997` → `@CBA_A3`), папка из `sourceEvidence` (`!Workshop/@…`), папка Steam с именем-ID, либо `publishedid` из `meta.cpp` папок списка запуска (только чтение). Ложного `MOD_REQUIRED_MISSING` на штатных картах больше нет.
- Если в реестре расходится необязательный блок `summary` с фактическим списком, это показывается как предупреждение `MANIFEST_SUMMARY_MISMATCH`; счёт всегда берётся из `worlds[]`.

## Как пользоваться

1. Откройте Control Center → план Antistasi → раздел ScenarioDocument v2.
2. «Новый документ» или «Открыть» сохранённый; при желании «Импортировать» старые drafts/presets (создаётся новый несохранённый документ, оригиналы не меняются).
3. Выберите карту из реестра (статус виден в списке и таблице), фракции, параметры A3U, режим ИИ, политику модов карты.
4. «Проверить документ» — структура и каталог A3U без записи на диск. «Сохранить документ» — запись в `data/antistasi/scenario-documents/<id>.json` с ревизией.
5. «Скомпилировать и проверить» — карта, фракции, ИИ, мод-лок по текущему списку модов запуска. Результат `ready` означает только «нет блокеров в исходниках»; в игру ничего не передаётся (`delivery: not-delivered`).

## Граница ответственности

- **Antistasi Ultimate v12.0.3** (Workshop `3020755032`, commit `ac1d1a2a…`) остаётся владельцем экономики, гарнизонов, штатного спавна/деспавна и сохранений. Это зафиксировано в документе константой `ownership` — изменить её нельзя.
- **ScenarioDocument v2** — единственный источник истины для авторинга в Control Center.
- **Runtime-сохранение кампании A3U** — отдельная истина. Документ его не читает и не пишет.
- War Architect расширяет A3U только через контракт. Один внешний bridge (NeroAI 5.0) используется только в режимах с LLM; в режиме `native` второго контроллера нет.

## Файлы

| Файл | Назначение |
|---|---|
| `antistasi-scenario-document.schema.json` | JSON Schema v2 |
| `antistasi-scenario-document.js` | структурная проверка, проверка по каталогу, `blank`, `importLegacy`, `exportLegacy`, `compileScenarioDocument` |
| `antistasi-scenario-document-store.js` | хранилище `data/antistasi/scenario-documents/` с проверкой ревизий |
| `antistasi-scenario-document-api.js` | маршруты `handleRoute` (GET/POST), проверка без сохранения, импорт из сохранённых v1, компиляция, сводка по картам, путь проекта, `meta.cpp` → Workshop ID |
| `antistasi-scenario-document-model.js` | чистые функции UI: статусы карт, сводка реестра, разбор модов, строка пути проекта |
| `antistasi-map-compat-manifest.js` | чтение реестра карт A20 (только чтение) |
| `antistasi-mod-lock.js` | замок модов для каждой карты и preflight |
| `antistasi-launch-gate.js` | gate обычного запуска Antistasi: ссылка `{id, revision}`, перекомпиляция по фактическому списку модов, список документов для главной панели |
| `antistasi-project-path.js` | поиск папки NeroAI 5.0 [Antistasi] для запуска |
| `antistasi-scenario-document-ui.js` | редактор (добавлен в `antistasi.html`) |

## Поля документа

`a3u` (pin), `ownership`, `world {worldId, missionClass}`, `sides.factionTemplates` (Occ/Inv/Reb/Riv/Civ), `a3uParams` (переопределения выбираемых параметров; без ключа действует значение A3U по умолчанию), `ai {mode: native|one-llm|two-llm, profiles {strategy, tactical}, temperature, maxTokens}`, `mods.perWorld[worldId] {requiredMods, allowedMods, conflicts, unlistedMods}`, `performance` (draft-only, не применяется), `extensions` (bases, radar, airDefense, artillery, cruiseMissiles, ballisticMissiles, aircraft, dynamicSpawn — у всех жёстко `status=draft-only`, `actuator=disabled`), `legacy` (дословные копии импортированных записей v1).

Профили ИИ ссылаются на узел из `profiles.json` (`nodeId`) и имя модели. Адреса и ключи API в документ не попадают.

## Параметры A3U

Редактировать можно все выбираемые параметры из pinned-каталога: их 135, число проверяется при загрузке каталога. Три неоднозначных параметра (`blockedParamKeys`) отклоняются с кодом `PARAM_BLOCKED`.

## Реестр карт (контракт A20, только чтение)

Путь: `a3ue-extender/addons/maps/catalog/war-architect-map-compat-v1.json`. Control Center читает его так:

- `schemaVersion: 1`;
- `source: { version: "12.0.3", tag: "v12.0.3", commit: "<40 hex>" }`. Вместо `tag`/`commit` допускаются имена `gitTag`/`gitCommit`. Источник должен совпадать с pin A3U;
- `worlds[]`: `worldId`, `terrainId`, `missionClass` (может быть `null` только у `blocked`), `supportMode` (`native-a3u` | `war-architect-extension` | `blocked`), `requiredMods[]` (строка с именем папки или `{id?, workshopId?, name? | modName?, requiredPbos?}`; без `id` берётся `workshopId`), `sourceEvidence{}`, `reasons[]` (у `blocked` хотя бы одна причина). Дополнительно могут быть `title`, `mapInfoStatus`, `navGridStatus` и информационный блок `summary`.

Правила:

- Число миров берётся из самого реестра, в коде оно не зашито.
- Карта может запускаться, только если в реестре она `native-a3u` и в pinned-каталоге A3U есть тот же `worldId` с тем же `missionClass`. Иначе она понижается до заблокированной: `NATIVE_WORLD_NOT_IN_PINNED_CATALOG` или `NATIVE_MISSION_CLASS_MISMATCH`. Поэтому Farabad не станет штатной картой A3U, даже если реестр так его пометит.
- Для `war-architect-extension` выдаётся блокер `MAP_EXTENSION_RUNTIME_NOT_IMPLEMENTED`. Для `blocked` — `MAP_BLOCKED_BY_MANIFEST` с причинами из реестра.
- Если реестра нет, выдаётся `manifest-missing`: выбор в документе сохраняется, но компиляция и запуск блокируются.
- Сводка покрытия показывает: каких миров pinned-каталога нет в реестре, какие карты добавлены сверх каталога (custom) и какие помеченные как native карты были понижены.

Реестр Antigravity появился 2026-10-30 (SHA-256 `d2703a5a…`). По тестам на этом файле: 68 миров, 67 «Штатная A3U · доступна», 1 «Заблокирована · нужен источник» (Farabad), покрытие pinned-каталога полное. Реестр может меняться — Control Center ничего не кэширует и перечитывает его при каждом запросе. Если файла нет, JSON сломан, источник не совпадает с pin или нарушен контракт, статус будет `manifest-missing` / `manifest-invalid-json` / `manifest-invalid`: список карт пуст, компиляция даёт `MAP_MANIFEST_UNAVAILABLE`, а документ по-прежнему можно редактировать и сохранять.

## Замок модов (fail-closed)

Обязательные моды = базовые (`@CBA_A3`, `@Antistasi Ultimate - Mod`) + `requiredMods` карты из реестра + `requiredMods` документа для этой карты. В режимах с LLM к ним добавляется `@NeroAI_Antistasi`.

Требование из реестра с Workshop ID считается выполненным, если в списке запуска есть папка с тем же именем, одна из его папок-алиасов (базовая папка для известного ID, папка из `sourceEvidence`, папка с именем-ID, `@<modName>`) или папка, чей `meta.cpp` содержит тот же `publishedid`. Сопоставленная так папка считается разрешённой. В результате компиляции видно, как совпало каждое требование (`modPreflight.requirementMatches`: `folder` / `alias` / `workshopId`) и откуда взят список модов (`modlineSource`: `launcher`, `launcher-missing`, `request`, `none`).

Коды блокеров:

- `MODLINE_NOT_PROVIDED`, `MODLINE_INVALID_OR_DUPLICATE`;
- `MOD_REQUIRED_MISSING`;
- `MOD_CONFLICT` (точная пара и причина);
- `MOD_NOT_ALLOWED_FOR_WORLD` (если `unlistedMods=block`);
- `MOD_POLICY_REQUIRES_CONFLICTING_PAIR`;
- `MOD_SECOND_AI_CONTROLLER` (`@NeroAI_Antistasi` в режиме `native`).

Политика берётся только для выбранной карты.

## Режимы ИИ

| Документ | Запуск (`core.validate`) | Мост | Проверка модели | Аддон NeroAI5 |
|---|---|---|---|---|
| `native` | `native` (только Antistasi) | нет | нет | не собирается и не загружается |
| `one-llm` | `single` | да | да: в gate до сохранения профиля и повторно при запуске | да |
| `two-llm` | `dual` | да | да: в gate до сохранения профиля и повторно при запуске | да |

Компиляция никогда не обращается к сети (`llmCallsDuringCompile: 0`).

## Путь запуска (P1.2)

Раньше `core.projects.antistasi` указывал на `C:\Users\Admin\NeroAI_5.0-antistasi`, а такой папки нет. Теперь путь ищется по порядку:

1. `WA_NEROAI_ANTISTASI_ROOT`;
2. `%USERPROFILE%\Desktop\ИИ\NeroAI_5.0-antistasi`;
3. старый путь рядом с проектом.

Папка принимается, только если в ней есть `bridge/server.js`, `tools/antistasi-launch.json` и `AGENTS.md` с пометкой `NeroAI 5.0 [Antistasi]`. Сервер не начинает запуск, если папка неполная. `launch.ps1` получает `antistasiRoot` в запросе и проверяет его ещё раз.

## Gate запуска из главной панели (этап 3)

Обычный запуск Antistasi из главной панели теперь идёт **только** по сохранённому ScenarioDocument v2. Путь Warlords не изменился.

Как запустить:

1. Во вкладке «Antistasi» сохраните документ. Перед этим нажмите «Скомпилировать и проверить».
2. На вкладке «Сценарий» выберите «Antistasi Ultimate — кампания». Появится блок «ScenarioDocument для запуска» со списком сохранённых документов. В каждой строке показаны название, карта, режим ИИ, ревизия и статус preflight («preflight готов» или «заблокирован: коды»).
3. Выберите строку и нажмите **«Выбрать эту ревизию»**. Документ со статусом «заблокирован» выбрать нельзя.
4. Нажмите обычную кнопку запуска.

Что делает сервер (`antistasi-launch-gate.js`, вызывается из `launchRoute` в `server.js`) до любых побочных эффектов, то есть до сохранения профиля, сборки PBO и запуска помощника:

- Принимает только ссылку `scenarioDocument: { id, revision }`. JSON документа от окна не принимается: ссылка с лишним полем (например, `document`) отклоняется.
- Загружает запись с диска и сверяет ревизию. Если документ сохранён позже, срабатывает `SCENARIO_DOCUMENT_STALE`.
- Заново компилирует документ. Проверка идёт по pinned-каталогам A3U, реестру карт и **фактическому списку модов помощника запуска**. Это `tools/antistasi-launch.json` плюс то, что добавит `launch.ps1`: аддон Zeus `@NeroAI_Curator_<hash>`, `@NeroAI_Flight`, `@NeroAI_Antistasi` в режимах с LLM (в `native` он убирается) и `@ace`, если включена галочка ACE (без галочки он убирается).
- Требует `status=ready` и совпадения world, мод-лока и режима ИИ. Для одной или двух LLM проверяет, что модель из документа есть в списке моделей узла. Это та же проверка `/models`, что и раньше. В режиме `native` сеть не трогается.
- После компиляции ещё раз читает документ. Если он изменился за это время, запуск отклоняется.
- Режим, узлы, модели, температура и лимит токенов берутся из документа. Поля «Модели и узлы» главной панели для Antistasi не используются. Соответствие: `native`→`native`, `one-llm`→`single`, `two-llm`→`dual`.

Дальше:

- `prepareAndLaunch` без пройденного gate не запускает Antistasi. После подготовки аддона, прямо перед записью `launch-request.json`, он заново компилирует документ по текущим pinned-каталогам и реестру карт, затем сверяет ревизию, содержимое (sha256), статус карты и итоговый список модов. Изменившийся или пропавший реестр блокирует запуск.
- В запрос записываются `scenarioDocument` (id, revision, sha256, worldId, aiMode) и `expectedMods`.
- `launch.ps1` сверяет итоговый `-mod` с `expectedMods` до копирования аддона. Регистр и порядок при сверке не важны. При расхождении или без `scenarioDocument` запуск останавливается.

Привязка к ревизии хранится только в открытом окне. Она сбрасывается в трёх случаях:

- в списке выбран другой документ;
- редактор сохранил новую ревизию этого документа (сообщение `nero-scenario-document`/`saved`);
- при обновлении списка оказалось, что ревизия на диске другая.

Для Antistasi кнопка запуска не делает предварительное «Сохранить всё»: профиль сохраняется только сервером и только после gate.

**«Preflight готов» ≠ игровая приёмка.** Статус означает лишь одно: документ, каталог, реестр карт и список модов согласованы в исходниках. Загрузку модов, миссии и кампании в Arma, работу ИИ и сохранений это не подтверждает. Их проверяют только в самой игре.

## Миграция и откат

- Миграции на месте нет. Старые campaign/world drafts, mission presets и пресеты запуска не переписываются. Импорт создаёт новый несохранённый документ и копирует исходники в `legacy` дословно.
- Если поля не изменялись, `exportLegacy` возвращает исходные записи один в один (`changed: false`). Изменённые возвращаются как копия с прежней ревизией: сохранить её можно только через старый редактор, и там сработает проверка ревизии.
- Откат этапа 3 (gate запуска): верните `server.js`, `index.html`, `launch.ps1`, `antistasi-scenario-document-ui.js`, `antistasi-launch-path.test.js`, `README_RU.md` и этот документ из `backups/a19-launch-gate-20261030/control-center/`, а `tests/control-launch.test.js` — из `backups/a19-launch-gate-20261030/tests/`. Затем удалите `antistasi-launch-gate.js` и `antistasi-launch-gate.test.js`.
- Откат этапа 2: вернуть файлы из `backups/a19-scenario-integration-20261030/` (`server.js`, `antistasi.html`, `antistasi-plan.css`, `antistasi-scenario-document-ui.js`, `antistasi-scenario-document-api.js`, `antistasi-scenario-document.js`, `antistasi-map-compat-manifest.js`, `antistasi-mod-lock.js`, тесты, `package.json`, этот документ) и удалить `antistasi-scenario-document-model.js`, `antistasi-scenario-document-routes.test.js`, `antistasi-scenario-document-ui-flow.test.js`.
- Полный откат A19: удалить `data/antistasi/scenario-documents/` (там только данные v2) и вернуть файлы из `backups/a19-scenario-document-20261030/` (`core.js`, `server.js`, `launch.ps1`, `antistasi.html`, `antistasi-plan.css`). Новые модули перечислены в таблице выше; их можно просто удалить.

## Ограничения A3U и Farabad

- Документ не управляет экономикой, гарнизонами, спавном/деспавном и сохранениями — это остаётся за Antistasi Ultimate v12.0.3. Runtime-сохранение кампании документ не читает и не пишет.
- «Доступна» в таблице карт значит только: реестр помечает карту `native-a3u`, и тот же `worldId` + `missionClass` есть в pinned-каталоге A3U. Наличие карты и модов в установленной игре, загрузку миссии и работу в Arma это не подтверждает.
- **Farabad заблокирована** («Заблокирована · нужен источник»): в A3U v12.0.3 нет миссии `Antistasi_Farabad` (missionClass `null`), нет статического mapInfo и NavGrid. Terrain-мод (Workshop `3667101730`, папка `@Walzton, USA Objects`) учитывается в мод-локе, но даже при наличии мода карта не запускается. Повысить её может только Antigravity в реестре после готового плана карты; Control Center не даст выдать её за штатную A3U — такая пометка понизится до `NATIVE_WORLD_NOT_IN_PINNED_CATALOG`, а `war-architect-extension` даст `MAP_EXTENSION_RUNTIME_NOT_IMPLEMENTED`.
- Реестр (`a3ue-extender/addons/maps/**`) ведёт Antigravity; Control Center его только читает.

## Что ещё не сделано

- Gate запуска (этап 3) проверен только автоматическими тестами: помощник запуска в них поддельный. Реальный запуск через Control Center → Steam → Arma не выполнялся.
- Кнопка «Скомпилировать и проверить» в редакторе пока сверяет документ только с `tools/antistasi-launch.json`. Gate и список в главной панели проверяют фактический список модов. Поэтому статусы могут расходиться в обе стороны:
  - в главной панели документ может быть заблокирован с `MOD_NOT_ALLOWED_FOR_WORLD` для `@NeroAI_Curator_<hash>` (этот мод добавляет только помощник запуска). Разрешите его в политике карты; имя папки curator меняется вместе с исходниками аддона;
  - в редакторе документ `native` может быть заблокирован с `MOD_SECOND_AI_CONTROLLER`, хотя запуск уберёт `@NeroAI_Antistasi`.

  Для запуска решает статус в главной панели.
- Режим `native` для Antistasi выбирается только в редакторе документа: в главной панели переключателя нет.
- Системы расширений (базы, радары, ПВО, артиллерия, ракеты, авиация, динамический спавн) существуют только как черновики.
- Сопоставление Workshop ID через `meta.cpp` проверено только на временных папках в тестах: реальную папку `!Workshop` из этой сессии прочитать нельзя.
- Приёмка в Arma runtime не проводилась.
