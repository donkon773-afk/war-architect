# Handoff Claude: план интеграции War Architect в Antistasi Ultimate

## Контекст и задача

Пользователь просит спроектировать план внедрения модификаций War Architect в Antistasi Ultimate и добиться полного управления редактированием сценария через наши средства. Нужен архитектурный план, не реализация и не изменение исходников.

## Ограничение перед стартом

На 2026-10-29 Claude Code сообщил: `You've hit your 5-hour limit · resets 5:50pm (Europe/Kyiv)`. До сброса квоты задание нельзя считать доставленным/выполненным. При продолжении сначала прочитай это задание и существующий промежуточный отчет; затем запусти Claude в указанном checkout. Не утверждай, что результат готов до получения отчета.

## Репозитории и закреплённые доказательства

- War Architect: `C:\Users\Admin\Architect War`
- Antistasi Ultimate upstream: `C:\Users\Admin\AppData\Local\Temp\AW_A3AU_v12.2.0`
- upstream: `Antistasi-Ultimate-Community/A3-Antistasi-Ultimate`, tag `v12.2.0`, commit `71d6dcfc8204afc1f3e5faa96d6a355cab05a2b3`; MIT license находится в `LICENSE`.
- Частичный разбор Claude: `C:\Users\Admin\Architect War\research\antistasi-ultimate-architecture-review-claude.md`. Он охватывает mission init/save-load и часть AI/objective/garrison/spawn. Он явно неполный; не считай его полным анализом исходников.
- Условие: сперва закончи недостающие части исходного анализа (экономика/progression, mission lifecycle, undercover/recon, UI/RPC, templates/maps/modsets/DLC/extenders/third-party); затем сравнивай реализацию War Architect с Antistasi.

## Уже обнаруженные реальные Antistasi-модули War Architect — обязательно изучить по коду, не повторять их по документации

- Control Center Antistasi editor/catalog/session/campaign: `control-center/antistasi.html`, `antistasi-world-catalog.js`, `antistasi-world-selection-store.js`, `antistasi-world-selection-draft.schema.json`, `antistasi-mission-preset.*`, `antistasi-campaign-*`, `antistasi-session-*`, `antistasi-launch-preflight.js`, `antistasi-isolated-session-*`, `antistasi-a3ue-preview.js`, `server.js`.
- A3UE bridge/runtime: `bridge/a3ue-config.js`, `a3ue-protocol.js`, `a3ue-server.js`, `start-a3ue.js`.
- Extender build/verification: `a3ue-extender/`, `tools/build-a3ue-extender.ps1`, `tools/verify-a3ue-candidate.js`.
- Campaign editing/build tools and scripts: `control-center/campaign-*`, `tools/build-campaign-operation.js`, `package-campaign-candidate.js`, `prepare-campaign-strategic.js`, `tools/campaign-assets/`.
- Existing plans/validations in `docs/`, schemas and tests under `tests/`; inspect for current boundaries and caveats.
- Core project descriptions/constraints: `README.md`, `control-center/README_RU.md`, `docs/CLAUDE_PROJECT_HANDOFF_RU.md`, `LAUNCHER_ARCHITECTURE_RU.md`.
- Раздели сценарный редактор/библиотеку, генератор/packer, extender PBO, bridge для AI и игровой runtime. Успешный preflight/build не равен acceptance в запущенной кампании.

## Что означает «полное управление редактированием сценария» — спроектировать конкретно

Предложи user-facing модель, где автор может создавать новый campaign scenario/template и менять всю доступную конфигурацию кампании через управляемые редакторы:

1. Мир/map: выбрать и проверить карту; размещать/перемещать/удалять или импортировать точки HQ, города, outposts, factories, resources, airports, seaports, objectives и маршруты; валидировать геометрию/радиусы/маркеры; preview на карте.
2. Стороны и шаблоны: faction/templates, составы, classnames/модовые зависимости, vehicles/equipment/loadouts, гарнизоны и стартовые ресурсы; проверки реальной доступности классов через установленный набор модов.
3. Campaign rules: экономика, HR, ресурсы, war/AI aggression, лимиты/частоты reinforcements, spawn budgets, victory/loss, параметры лобби, fog-of-war/undercover и side mission pool/weights.
4. Стратегия и AI: редактировать bounded doctrines/приоритеты/ограничения для штатного Antistasi commander и интеграций; native Arma AI продолжает movement/combat. Уточнить, что является только данными/шаблоном, что требует extender SQF, что unsupported.
5. Campaign/runtime persistence: отдельные идентичности scenario template, published campaign package, текущего сохранения/запуска; versioned schema/migrations, save-compatible immutable releases, новые кампании не перезаписывают активный save.
6. Authoring flow: draft -> validation -> preview/diff -> build immutable candidate -> package -> isolated launch -> evidence -> publish/install, с rollback. Явно отделить правку пользовательских сценариев от модификации upstream Antistasi core.
7. UI: перечислить экраны/панели, какие поля редактируются, какие карты/списки/таблицы/инспекторы нужны; права/валидации/ошибки и путь каждого изменения до runtime файла.
8. Extensibility: сравнить mission-level config/map data, supported A3UExtender interface, отдельный War Architect addon, upstream fork/core patch. Выбрать рекомендуемый путь с причинами, зависимостями, рисками и критериями, когда нужен fork.

## Требуемый результат

Создай только Markdown-план `C:\Users\Admin\Architect War\research\antistasi-war-architect-integration-plan-claude.md`. Не меняй игровой код, PBO, установленные файлы, saves или документацию реализации. Не запускай Arma, сборки или тесты.

В отчёте нужны:

- Executive recommendation и краткое объяснение, насколько уже существующие A3UE editors/adapters закрывают запрос, какие gap остаются.
- As-is architecture: таблица компонент War Architect -> ответственность -> доказательства `path:line` -> зрелость/ограничение.
- Antistasi extension surfaces и source-level compatibility: точные точки расширения и evidence `path:line`; отдельно source fact vs inference.
- UX blueprint для «Scenario Workbench» с детализацией всех редактируемых слоёв выше.
- Target architecture/data contracts: Scenario Draft, map/objective graph, factions/templates, campaign rules, strategy doctrine, build manifest, run/save identity, versioning/migration, source hashes and mod dependency lock. Псевдосхемы можно компактно.
- Компоненты и границы: UI, domain services, adapters, static/data authoring, mission compiler, extender/addon, runtime bridge; authoritative server state/locality/networking; LLM только bounded proposals.
- Выбор integration path и tradeoffs; preserve upstream update compatibility; third-party license/notices.
- Поэтапная дорожная карта с deliverables, prerequisites, acceptance gates и dependency order; приоритизируй первый vertical slice.
- Риски, неразрешённые вопросы пользователя, явный список unsupported/needs-engine-proof.
- Матрица acceptance: source validation, generated package inspection, isolated launch, campaign load/save compatibility, in-game editor workflow, multiplayer/JIP, performance, Steam/update compatibility. Не выдавай ни один gate за выполненный.
- Все ключевые выводы привязывай к конкретным строкам исходников обоих репозиториев; документы считать контекстом, код — свидетельством. Любые неподтверждённые assumptions маркировать.

Не считай «полное управление» равным исполнению произвольного SQF. Раздели безопасные data-driven поля и функции, требующие написания/ревью SQF. В конце дай краткие решения, которые нужны от пользователя только если нельзя выбрать их инженерно.
