# Архитектурный аудит A3-Antistasi-Ultimate v12.2.0 (Source-Grounded Audit)

Настоящий отчёт представляет собой глубокий статический аудит исходного кода официального чекаута **A3-Antistasi-Ultimate v12.2.0** (`A3A/addons/core/Includes/script_version.hpp:1-4`). Анализ выполнен исключительно на основе конфигурационных файлов (`config.cpp`, `*.hpp`, `*.inc`) и скриптов SQF/FSM без запуска движка Arma 3 и без модификации файлов репозитория.

Каждое утверждение строго разделено по эпистемическому статусу:
* **[ФАКТ]** — непосредственно доказано строками конфигурации или SQF-кодом репозитория с указанием точного `path:line`.
* **[ВЫВОД]** — архитектурное следствие, логически вытекающее из реализации связей компонентов и структур данных.
* **[ДОПУЩЕНИЕ]** — поведение в рантайме движка Real Virtuality, зависящее от сетевых задержек, фреймрейта сервера, клиентских конфигураций или сторонних модов, которое невозможно стопроцентно гарантировать чисто статическим анализом.

---

## 1. Карта модулей, границы пакетов и жизненный цикл

### 1.1. Границы PBO-пакетов и декомпозиция подсистем
Проект разбит на независимые PBO-аддоны в каталоге `A3A/addons/`. В каждом аддоне объявлен префикс `A3A` (`A3A/addons/core/Includes/script_mod.hpp:3-4`), а макрос `ADDON` раскрывается в `A3A_<component>`:

1. **`A3A_core`** (`A3A/addons/core/config.cpp:3-35`):
   * **[ФАКТ]** Центральное ядро миссии. Зависит от `A3A_events` (`requiredAddons[] = {"A3A_events"};`, L28). Блокирует загрузку при наличии аддона `a3uebet_main` (L29).
   * **[ФАКТ]** Инкапсулирует базовые подсистемы: AI, Ammunition, Base, Convoy, CREATE, Dialogs, EventHandler, Events, Garrison, init, Intel, Missions, ModsAndDLC, OrgPlayers, Pathfinding, Punishment, REINF, Reinforcements, Revive, Runways, SalvageRope, Save, Supports, Templates, Time, Undercover (`A3A/addons/core/CfgFunctions.hpp:6-894`).
2. **`A3A_events`** (`A3A/addons/events/config.cpp:3-15`):
   * **[ФАКТ]** Базовый слой маршрутизации событий CBA. Не имеет зависимостей (`requiredAddons[] = {};`, L9).
   * **[ФАКТ]** Содержит `Events.hpp` (`A3A/addons/events/Events.hpp:1-14`), где макросом `REPLACE_EVENT` старые события Antistasi транслируются в строковые константы CBA-событий.
3. **`A3A_ultimate`** (`A3A/addons/ultimate/config.cpp:3-18`):
   * **[ФАКТ]** Расширение Ultimate. Зависит от `A3A_events` (L12). Регистрирует предметы отмычек (`LockpickKit_MultiUse`, `LockpickKit_SingleUse`, L8), механику Зоны/Аномалий STALKER (`A3A/addons/ultimate/CfgFunctions.hpp:76-82`), зомби-волны (L113-123), механику тумана войны / скрытия маркеров (L124-131), черного рынка (L13-18) и плагины (`A3A/addons/ultimate/plugins/`).
4. **`A3A_scrt`** (`A3A/addons/scrt/config.cpp:3-15`):
   * **[ФАКТ]** Модуль скриптовых систем SCRT: точка сбора (Rally Points), дилер оружия (Trader), сбор лута (Loot), строительство фортификаций (Build), заставы (Outpost), система Соперников (Rivals) и случайные энкаунтеры (`A3A/addons/scrt/CfgFunctions.hpp:1-308`).
5. **`A3A_hals`** (`A3A/addons/hals/config.cpp:3-15`):
   * **[ФАКТ]** Интегрированный магазин HALs Store (`Addons/store`, `Addons/money`), предоставляющий интерфейс торговли и инвентаря для оружейного дилера (`A3A/addons/scrt/Trader/fn_trader_setStockType.sqf:151`).
6. **`A3A_logistics`** (`A3A/addons/logistics/config.cpp:3-15`):
   * **[ФАКТ]** Модульная логистическая система узлов (`CfgLogistics.hpp`), позволяющая грузить ящики, стационарные турели и технику в кузова транспортных средств с поддержкой десятков модов (RHS, CUP, 3CB, VN, WS, SPE и др.).
7. **`A3A_garage`** (`A3A/addons/garage/config.cpp:3-15`):
   * **[ФАКТ]** Система Heritage Garage (`HR_GRG`). Управляет общим и персональным пулом техники, сериализацией состояния (топливо, урон компонентов, пилоны вооружения, анимации) и интерактивным позиционированием (`fn_confirmPlacement.sqf`).
8. **`A3A_jeroen_arsenal`** (`A3A/addons/jeroen_arsenal/config.cpp:3-15`):
   * **[ФАКТ]** Модифицированный виртуальный арсенал Jeroen (`JNA`), оперирующий массивом из 27 вкладок (`jna_dataList`), поддерживающий ограничения по количеству (`minWeaps`) и бесконечные анлоки.
9. **`A3A_gui`** (`A3A/addons/gui/config.cpp:3-15`):
   * **[ФАКТ]** Фреймворк пользовательского интерфейса (DoomGUI), содержащий диалоги главного меню, найма, закупки техники, черного рынка и сетапа кампании (`A3A/addons/gui/dialogues/`).
10. **`A3A_patcom`** (`A3A/addons/patcom/config.cpp:3-15`):
    * **[ФАКТ]** Patrol Commander: генерация гражданской атмосферы (звуки паники, разговоры, радио, собаки), поведение патрулей и контрбатарейная артиллерия (`A3A/addons/patcom/CfgFunctions.hpp:1-58`).
11. **`A3A_maps`** (`A3A/addons/maps/config.cpp:3-15`):
    * **[ФАКТ]** Содержит миссии под более чем 50 островов (`Antistasi_<WorldName>.<WorldName>`), шаблоны `mapInfo.hpp` и предрасчитанные навигационные сетки дорог `navGrid.sqf`.
12. **`A3A_zeus`** (`A3A/addons/zeus/config.cpp:3-15`):
    * **[ФАКТ]** Интеграция с куратором (Zeus): регистрация юнитов сторон, модулей спавна и аудит/логирование действий админов (`fn_initZeusLogging.sqf`).
13. **`A3A_config_fixes`** (`A3A/addons/config_fixes/config.cpp:4-15`):
    * **[ФАКТ]** Набор правок конфигураций внешних модов (3CBF, CSLA, CUP, GM, IFA, RF, SOG, SPE, WS и др.).

---

### 1.2. Мета-конфигурация CfgFunctions, XEH и инициализация движка

* **[ФАКТ]** В `A3A/addons/core/CfgFunctions.hpp:418` объявлена единственная функция уровня preInit движка Arma 3:
  ```cpp
  class initPreJIP { preInit = 1; };
  ```
* **[ФАКТ]** Аддон `garage` объявляет функцию postInit: `A3A/addons/garage/CfgFunctions.hpp:99` (`postInit = 1;`).
* **[ФАКТ]** Расширенная система инициализации опирается на **CBA Extended Event Handlers (XEH)** (`A3A/addons/core/CfgEventHandlers.hpp:1-25`, `A3A/addons/ultimate/config.cpp:20-22`):
  * `Extended_PreInit_EventHandlers`: запускает `call A3U_fnc_init` (`A3A/addons/ultimate/CfgEventHandlers.hpp`), компилирует предзагрузочные скрипты плагинов `XEH_preInit.sqf`.
  * `Extended_PostInit_EventHandlers`: запускает `clientInit = "call A3A_core_fnc_initBuilderEvents";`, `init = "call A3U_fnc_postInit";`, а также серверные и клиентские хуки плагинов (`XEH_postInitClient.sqf`, `XEH_postInitServer.sqf`).
  * `Extended_InitPost_EventHandlers`: навешивает авто-обработчики на классы техники и объектов ландшафта (например, скрытие объектов через `A3A_fnc_handlerTerrainObjectHiderPostInitClient`, продажу через ящики `ReammoBox_F`).

---

### 1.3. Запуск миссии: Server, Client, Headless Client

Точкой входа в сценарий является файл миссии карты, например `A3A/addons/maps/Antistasi_Altis.Altis/`:
* `initServer.sqf:1` содержит: `call A3A_fnc_initServer;`.
* `initPlayerLocal.sqf:1` содержит: `_this spawn A3A_fnc_initClient;`.
* `onPlayerRespawn.sqf:1` содержит: `_this call A3A_fnc_onPlayerRespawn;`.

```mermaid
sequenceDiagram
    autonumber
    participant PreJIP as A3A_fnc_initPreJIP (preInit)
    participant Srv as Dedicated Server (initServer.sqf)
    participant FSM as initSetupMonitor.fsm
    participant HC as Headless Client (initPlayerLocal)
    participant Cli as Client Player (initPlayerLocal)

    Note over PreJIP: Выполняется на всех машинах (Unscheduled)
    PreJIP->>PreJIP: Проверка версии миссии и конфликтов CfgFunctions
    PreJIP->>PreJIP: Генерация таблиц uintToHex и shortID

    Note over Srv: Серверный поток (initServer.sqf)
    Srv->>Srv: initVarCommon, initZones
    Srv->>FSM: Запуск FSM сетапа кампании
    Srv->>Srv: loadNavGrid, JNA Preload, patrolInit
    FSM->>Srv: Выбор параметров/сохранения -> выставлен A3A_saveData
    Srv->>Srv: setGameParameters, initVarServer, loadServer / initGarrisons
    Srv->>Srv: serverInitDone = true (publicVariable)
    Srv->>Srv: Запуск постоянных циклов (distance, resourcecheck, aggro, save)

    Note over HC: Headless Client поток
    HC->>HC: initVarCommon, loadNavGrid
    HC->>Srv: Ожидание serverInitDone
    HC->>Srv: [clientOwner] remoteExecCall ["A3A_fnc_addHC", 2]
    Note over HC: HC завершает initClient и готов принимать задачи

    Note over Cli: Клиентский поток
    Cli->>Cli: initVarCommon, JNA Preload
    Cli->>Srv: Ожидание initZonesDone и A3A_startupState == "completed"
    Cli->>Cli: Установка локальных EH (FiredMan, InventoryOpened, GetInMan)
    Cli->>Cli: Добавление addAction на штабные объекты (boxX, flagX, mapX, vehicleBox)
    Cli->>Srv: [] remoteExecCall ["A3A_fnc_assignBossIfNone", 2]
    Cli->>Cli: initClientDone = true, триггер CBA_EVENT_CLIENT_INIT_DONE
```

#### Трассировка маршрутов по машинам:
1. **Фаза Pre-JIP (`A3A/addons/core/functions/init/fn_initPreJIP.sqf:1-60`)**:
   * **[ФАКТ]** Выполняется вне шедулера (`Environment: Unscheduled`, L16) на сервере и всех входящих клиентах до создания объектов игрока.
   * **[ФАКТ]** Проверяет наличие старых версий миссии (`missionConfigFile/"CfgFunctions"/"A3A"`, L36), проверяет совместимость версий (`getArray (missionConfigFile/"A3A"/"version")`, L47) по `MINIMUM_MISSION_VERSION_AR` (`10,0,0`, L48; `A3A/addons/core/Includes/script_mod.hpp:19`).
   * **[ФАКТ]** Инициализирует таблицы коротких ID и хекс-конвертера (`A3A_fnc_uintToHexGenTables`, `A3A_fnc_shortID_init`, L57-58).

2. **Серверный маршрут (`A3A/addons/core/functions/init/fn_initServer.sqf:1-419`)**:
   * **[ФАКТ]** Публикует `logLevel` и `A3A_serverVersion` (L5, L10).
   * **[ФАКТ]** Прячет глобальные объекты штаба (`boxX`, `flagX`, `vehicleBox`, `mapX`, `petros`) через `hideObjectGlobal true` (L22-26).
   * **[ФАКТ]** Вызывает `A3A_fnc_initVarCommon` (L44), `A3A_fnc_initZones` (L45) и запускает конечный автомат `initSetupMonitor.fsm` (L48).
   * **[ФАКТ]** Фоновая фаза: инициализирует BIS Dynamic Groups (`["Initialize"] call BIS_fnc_dynamicGroups;`, L55), буксировку `fn_advancedTowingInit.sqf` (L58), загружает сетку навигации дорог `A3A_fnc_loadNavGrid` (L61), узлы маркеров `A3A_fnc_addNodesNearMarkers` (L62), предзагружает кэш арсенала JNA `["Preload"] call jn_fnc_arsenal;` (L66) и `A3A_fnc_patrolInit` (L72).
   * **[ФАКТ]** Точка синхронизации: `waitUntil {sleep 0.1; !isNil "A3A_saveData"};` (L77).
   * **[ФАКТ]** Применяет параметры кампании через `A3A_fnc_setGameParameters` (L83), генерирует CBA-событие `CBA_EVENT_SERVER_STARTUP` (L86), инициализирует `boxX call jn_fnc_arsenal_init;` (L92) и `A3A_fnc_initVarServer` (L95).
   * **[ФАКТ]** Ветвление типа старта (L111-197): при загрузке вызывает `A3A_fnc_loadServer;` (L132); при новой игре — `A3A_fnc_initGarrisons;` (L137), производит первоначальную выдачу инвентаря повстанцев из `initialRebelEquipment` шаблона (L156-184) и позиционирует штаб (`A3A_fnc_relocateHQObjects;`, L196).
   * **[ФАКТ]** Завершение серверного сетапа: устанавливает `serverInitDone = true; publicVariable "serverInitDone";` (L314), `A3A_startupState = "completed"; publicVariable "A3A_startupState";` (L316), рассылает локальное событие `CBA_EVENT_SERVER_INIT_DONE` (L320) и стартует пулы шедулерных циклов (L324-356).

3. **Маршрут Headless Client (HC) (`A3A/addons/core/functions/init/fn_initClient.sqf:43-111`)**:
   * **[ФАКТ]** HC выполняет `initClient.sqf` (поскольку `hasInterface == false` и `isServer == false`).
   * **[ФАКТ]** Инициализирует общие переменные `A3A_fnc_initVarCommon` (L44), JNA предзагрузку (L49), переменные патрулей `A3A_fnc_patrolInit` (L54), навигационную сетку `A3A_fnc_loadNavGrid` (L56).
   * **[ФАКТ]** Дожидается `serverInitDone` (`waitUntil { sleep 0.1; !isNil "serverInitDone" };`, L57), добавляет узлы `A3A_fnc_addNodesNearMarkers` (L58).
   * **[ФАКТ]** Досрочный выход: перемещает фиктивного юнита HC в безопасную точку (`player setPosATL (markerPos respawnTeamPlayer vectorAdd [-100, -100, 0]);`, L109), регистрирует свой `clientOwner` на сервере через `[clientOwner] remoteExecCall ["A3A_fnc_addHC", 2];` (L110) и прерывает выполнение `initClient` (L108).

4. **Маршрут обычного игрока (`A3A/addons/core/functions/init/fn_initClient.sqf:113-703`)**:
   * **[ФАКТ]** Клиент блокируется до завершения инициализации зон и сервера: `waitUntil { sleep 0.1; !isNil "initZonesDone" };` (L73), проверяет совпадение версий клиента и сервера (L75), ожидает перехода `A3A_startupState == "completed"` (L82-88).
   * **[ФАКТ]** Перемещает игрока в безопасную позицию вокруг маркера возрождения штаба (L140-152), назначает флаг спавнера `player setVariable ["spawner", true, true];` (L154).
   * **[ФАКТ]** Навешивает критические обработчики маскировки (Undercover): `FiredMan` (L207-230), `InventoryOpened` (L232-258), `HandleHeal` (L260-279).
   * **[ФАКТ]** Навешивает контекстные действия (`addAction`) на объекты штаба `boxX` (L509), `flagX` (L514, L516), `vehicleBox` (L528, L531), `mapX` (L540, L543, L560, L578), а также действие переноса активов `A3A_fnc_carryItem` (L581-583).
   * **[ФАКТ]** Запускает персональный диалог загрузки сохранения `A3A_fnc_createDialog_shouldLoadPersonalSave` (L609).
   * **[ФАКТ]** Регистрирует CBA-обработчик сохранения данных игрока сервером `CBA_EVENT_SERVER_PLAYER_SAVE` (L689-699) и оповещает систему событием `CBA_EVENT_CLIENT_INIT_DONE` (L703).

---

### 1.4. Архитектура циклов шедулера (Scheduler Loops)

Все периодические процессы системы работают как параллельные бесконечные циклы `while {true} do { sleep ... }` в шедулерном (Scheduled) окружении:

| Цикл / Функция | Интервал | Окружение | Строки источника | Назначение |
|---|---|---|---|---|
| `A3A_fnc_distance` | Непрерывно (с динамическим sleep) | Сервер, Scheduled | `A3A/addons/core/functions/Base/fn_distance.sqf:1-487` | Конечный автомат симуляции маркеров (ENABLED / DISABLED / DESPAWN) |
| `A3A_fnc_resourcecheck` | 600 секунд (10 мин) | Сервер, Scheduled | `A3A/addons/core/functions/init/fn_resourcecheck.sqf:48-51` | Экономический тик: зарплаты, HR, налоги, проверка условий победы/поражения, квесты дилера и соперников |
| `A3A_fnc_aggressionUpdateLoop` | 60 секунд (1 мин) | Сервер, Scheduled | `A3A/addons/core/functions/Base/fn_aggressionUpdateLoop.sqf:10-115` | Расчет пулов ресурсов атаки/обороны Оккупантов и Захватчиков, запуск атак |
| `A3A_fnc_garbageCleanerTracker` | 300 секунд (5 мин) | Сервер, Scheduled | `A3A/addons/core/functions/init/fn_initServer.sqf:327` | Очистка трупов, брошенного оружия, кратеров и уничтоженной техники |
| `A3A_fnc_despawnQueueProcessor` | 1-2 секунды | Сервер, Scheduled | `A3A/addons/core/functions/init/fn_initServer.sqf:328` | Асинхронное безопасное удаление юнитов и техники из очереди `GVAR(despawnQueue)` |
| `SCRT_fnc_rivals_activityUpdateLoop` | Динамический | Сервер, Scheduled | `A3A/addons/core/functions/init/fn_initServer.sqf:329` | Расчет уровня активности фракции Соперников |
| `SCRT_fnc_rivals_eventLoop` | Динамический | Сервер, Scheduled | `A3A/addons/core/functions/init/fn_initServer.sqf:330` | Запуск случайных враждебных акций Соперников (шахид-мобили, минометные налеты) |
| `SCRT_fnc_encounter_gameEventLoop` | Динамический (опционально) | Сервер, Scheduled | `A3A/addons/core/functions/init/fn_initServer.sqf:332` | Запуск глобальных окружающих событий (воздушный трафик, стычки полиции) |
| Autosave Loop | `autoSaveInterval` (по умолч. 3600 с) | Сервер, Scheduled | `A3A/addons/core/functions/init/fn_initServer.sqf:338-350` | Проверка наличия игроков и вызов `A3A_fnc_saveLoop` |
| `Undercover Loop` | 1 секунда | Клиент, Scheduled | `A3A/addons/core/functions/Undercover/fn_goUndercover.sqf:83-339` | Проверка видимости оружия, подозрительного транспорта, компрометации |

---

### 1.5. Локальность, JIP и удаленное выполнение (Remote Execution)

* **[ФАКТ]** Конфигурация сетевой безопасности `A3A/addons/maps/MissionDescription/CfgRemoteExec.hpp:1-17` устанавливает:
  ```cpp
  class Functions { mode = 2; jip = 1; allowedTargets = 0; };
  class Commands { mode = 2; jip = 1; allowedTargets = 0; };
  ```
  **[ВЫВОД]** Движковый белый список полностью открыт (`mode = 2`, Allow All) для всех целей (`allowedTargets = 0`) с разрешением JIP (`jip = 1`). Фильтрация прав возложена исключительно на SQF-код функций (проверки `isServer`, `admin owner`, `player == theBoss`).
* **[ФАКТ]** Балансировщик Headless Client `A3A_fnc_scheduler` (`A3A/addons/core/functions/Base/fn_scheduler.sqf:1-24`):
  * При отсутствии HC отправляет вызов на сервер: `_params remoteExec [_function, 2]` (L9).
  * При наличии подключенных HC находит машину с наименьшим количеством локальных юнитов (`{owner _x == _hcID} count allUnits`, L16) по отношению к серверу (`({local _x} count allUnits) * 2`, L13) и выполняет RPC: `_params remoteExec [_function, _targetID]` (L24).
* **[ФАКТ]** Соглашения переменных: критические глобальные состояния синхронизируются через `publicVariable` (`tierWar`, `serverInitDone`, `resourcesFIA`, `hr`, `sidesX`, `garrison`, `unlockedWeapons`).
* **[ВЫВОД]** JIP-клиенты при подключении автоматически получают текущие значения всех широковещательных переменных (`publicVariable`), а затем запрашивают персональную синхронизацию списков уничтоженных зданий (`fn_initClient.sqf:101`).

---

## 2. Сквозные цепочки выполнения (End-to-End Traces)

### 2.1. Инициализация кампании, загрузка и сохранение (Campaign Init / Load / Save)

```mermaid
flowchart TD
    subgraph Save_Pipeline ["Процесс сохранения (fn_saveLoop.sqf)"]
        S1["Вызов A3A_fnc_saveLoop (Сервер)"] --> S2["Событие CBA_EVENT_SERVER_GAME_SAVE"]
        S2 --> S3["Сбор данных клиентов: CBA_EVENT_SERVER_PLAYER_SAVE (UUID)"]
        S3 --> S4["Ожидание ответов клиентов до saveWaitClientDataTimeout"]
        S4 --> S5["Сериализация: гараж HR_GRG, статики, гарнизоны, маркеры, JNA, агрессия"]
        S5 --> S6["Запись единого Hashmap: A3A_saveDataHM в missionProfileNamespace"]
        S6 --> S7["saveMissionProfileNamespace / saveProfileNamespace"]
        S7 --> S8["Событие CBA_EVENT_SERVER_GAME_SAVED"]
    end

    subgraph Load_Pipeline ["Процесс загрузки (fn_loadServer.sqf)"]
        L1["Вызов A3A_fnc_loadServer (Сервер)"] --> L2["Чтение saveDataPlugins -> CBA_EVENT_SERVER_GAME_LOAD"]
        L2 --> L3["Итерация по ключам через A3A_fnc_getStatVariable -> fn_loadStat.sqf"]
        L3 --> L4["Восстановление JNA арсенала и перерасчет категорий unlocked*"]
        L4 --> L5["Обновление маркеров карты A3U_fnc_mrkUpdateBulk"]
        L5 --> L6["Восстановление агрессии A3A_fnc_calculateAggression"]
        L6 --> L7["Перерасчет военного уровня A3A_fnc_tierCheck"]
        L7 --> L8["Десериализация игроков в A3A_playerSaveData"]
        L8 --> L9["statsLoaded = 0; publicVariable statsLoaded;"]
    end
```

#### Трассировка сохранения (`A3A/addons/core/functions/Save/fn_saveLoop.sqf:1-618`):
1. **Блокировка параллелизма**: сервер проверяет `if (savingServer) exitWith {}; savingServer = true;` (L12-13).
2. **Плагинный хук**: рассылает `[CBA_EVENT_SERVER_GAME_SAVE, [_saveDataPlugins]] call FUNCMAIN(triggerLocalEvent);` (L20).
3. **Синхронизация игроков**:
   * Для каждого подключенного игрока генерируется уникальный UUID: `_uuid = [] call CBA_fnc_createUUID;` (L60).
   * Игроку отправляется целевое событие `CBA_EVENT_SERVER_PLAYER_SAVE` (L62).
   * Сервер ожидает заполнения `missionNamespace getVariable _uuid` в цикле `while { keys _waitData isNotEqualTo [] }` до таймаута `GVAR(saveWaitClientDataTimeout)` (L77-105).
   * Полученные данные игрока сохраняются через `[_uid, _player, true, _pluginsData] call A3A_fnc_savePlayer;` (L98) и `A3A_fnc_savePlayerStat` (L126).
4. **Сериализация мира в единый HashMap `A3A_saveDataHM`**:
   * Сохраняются параметры, фракции, дата, погода, уничтоженные здания, агрессия сторон (`A3A_fnc_setStatVariable`, L145-199).
   * Происходит денежный возврат за технику в группах повстанцев и ящики лута (L231-271).
   * Сохраняются списки статических турелей `staticsX` (L334), построек `constructionsX` (L351), инвентарь арсенала `jna_dataList` (L357), поддержка городов `prestigeOPFOR`/`prestigeBLUFOR` (L369-370), гарнизоны `garrison` и `wurzelGarrison` (L392-393), минные поля `minesX` (L417), заставы `watchpostsFIA`, `roadblocksFIA`, `aapostsFIA`, `atpostsFIA`, `hmgpostsFIA` (L426-450), ресурсы врага `enemyResources` (L556), осведомленность о штабе `HQKnowledge` (L559).
5. **Атомарная запись на диск**:
   * Вся структура сохраняется одной переменной: `_namespace setVariable [format ["A3A_saveData_%1", _campaignID], A3A_saveDataHM];` (L600).
   * Сброс профиля: `saveMissionProfileNamespace` или `saveProfileNamespace` (L602).
   * Событие завершения: `[CBA_EVENT_SERVER_GAME_SAVED, ...] call FUNCMAIN(triggerLocalEvent);` (L605).

#### Трассировка загрузки (`A3A/addons/core/functions/Save/fn_loadServer.sqf:1-209`):
1. **Событие начала загрузки**: считывает `saveDataPlugins` и рассылает `CBA_EVENT_SERVER_GAME_LOAD` (L27).
2. **Десериализация переменных**: в цикле `forEach` вызывает `A3A_fnc_getStatVariable` (L35-97), который извлекает значение из `A3A_saveDataHM` и передает его в гигантский свитч `A3A_fnc_loadStat` (`A3A/addons/core/functions/Save/fn_loadStat.sqf:1-758`).
3. **Восстановление разблокировок арсенала**: итерирует по `jna_dataList`, отбирает предметы с количеством `-1` и регистрирует их через `A3A_fnc_unlockEquipment;` (L113-128).
4. **Обновление маркеров**: вызывает `A3U_fnc_mrkUpdateBulk` для всех баз, аванпостов и радиовышек (L142-144).
5. **Перерасчет состояния**: восстанавливает стек агрессии `A3A_fnc_calculateAggression;` (L158), активность соперников `SCRT_fnc_rivals_calculateActivity;` (L159), рассчитывает военный уровень `[true] call A3A_fnc_tierCheck;` (L171).
6. **Завершение**: восстанавливает `A3A_playerSaveData` (L186-197), подписывается на событие спавна локаций `CBA_EVENT_SERVER_SPAWN_LOCATION` (L201), публикует `statsLoaded = 0; publicVariable "statsLoaded";` (L203).

---

### 2.2. Захват локаций и прогрессия целей (Location Ownership & Capture)

```mermaid
sequenceDiagram
    autonumber
    participant Flag as Флагштог / Триггер зоны
    participant Srv as Сервер (fn_markerChange.sqf)
    participant Aggro as Система агрессии (addAggression)
    participant Tier as Расчет тира (fn_tierCheck.sqf)
    participant Atk as Контратака (fn_singleAttack.sqf)

    Flag->>Srv: Захват флага игроком / гибель гарнизона -> [_winner, _markerX] call A3A_fnc_markerChange
    Note over Srv: Проверка блокировок (tierWar < 3 для аэродромов/баз)
    Srv->>Srv: sidesX setVariable [_markerX, _winner, true]
    Srv->>Srv: garrison setVariable [_markerX, [], true]
    
    alt Победитель - Повстанцы (teamPlayer)
        Srv->>Srv: Капитуляция остатков гарнизона (A3A_fnc_surrenderAction)
        Srv->>Atk: Расчет ресурсов обороны проигравшего -> планирование контратаки A3A_fnc_singleAttack
        Srv->>Tier: Перерасчет тира войны [] call A3A_fnc_tierCheck
        Srv->>Srv: Проверка уничтожения фракции SCRT_fnc_common_defeatFactionIfPossible
    else Победитель - Враг (Occupants / Invaders)
        Srv->>Aggro: Начисление штрафов агрессии по шкале
        Srv->>Srv: Назначение задержки активности маркера addTimeForIdle
    end

    Srv->>Srv: Публикация CBA_EVENT_SERVER_MARKER_CHANGE
    Srv->>Flag: Смена текстуры флага и обновление маркера карты
```

#### Трассировка захвата (`A3A/addons/core/functions/Base/fn_markerChange.sqf:1-408`):
1. **Валидация захвата** (L9-15):
   * Если победитель `teamPlayer`, маркер является аэродромом или военной базой, а `tierWar < 3` — захват прерывается (`exitWith {}`, L9-10).
   * Проверка на повторный вызов и гонку: `if (_markerX in markersChanging) exitWith {}; markersChanging pushBackUnique _markerX;` (L14-15).
2. **Смена владельца и сброс гарнизона** (L48-56):
   * `garrison setVariable [_markerX, [], true];` (L48).
   * `sidesX setVariable [_markerX, _winner, true];` (L49).
   * Сброс очередей гарнизонов Wurzel: `garrison setVariable [format ["%1_garrison", _markerX], [], true];` (L54).
3. **Реакция на победу повстанцев (`_winner == teamPlayer`)** (L61-85):
   * Остатки гарнизона сдаются: `{ [_x] remoteExec ["A3A_fnc_surrenderAction", _x] } forEach _oldGarrison;` (L65).
   * Расчет бюджета контратаки: `_resources = [_loser, teamPlayer, _markerX, 0.6] call A3A_fnc_maxDefenceSpend;` (L68).
   * Если бюджет достаточен, немедленно планируется QRF-контратака: `[[_markerX, _loser, _vehCount, _reveal], "A3A_fnc_singleAttack"] call A3A_fnc_scheduler;` (L80).
4. **Влияние на поддержку населения и агрессию** (L140-300):
   * Захват аэродрома повстанцами: дает скачок агрессии `_prestigeOccupants = [50, 150];` (L149), падение поддержки оккупантов в городах.
   * Захват аванпоста: `[30, 150]` (L203).
   * Потеря базы повстанцами: снижает агрессию и накладывает штрафы на поддержку.
5. **Финализация** (L401-406):
   * Маркер удаляется из `markersChanging` (L401).
   * Триггерится событие: `[CBA_EVENT_SERVER_MARKER_CHANGE, [_markerX, _winner, _loser]] call FUNCMAIN(triggerLocalEvent);` (L402).
   * Проверка поражения фракции: `[_loser] call SCRT_fnc_common_defeatFactionIfPossible;` (L405).

---

### 2.3. ИИ-командующий, агрессия, спавн и виртуальные гарнизоны

#### 1. Конечный автомат спавна и виртуализации (`A3A/addons/core/functions/Base/fn_distance.sqf:1-487`):
* **[ФАКТ]** Для каждого маркера отслеживается состояние `spawner getVariable _marker`:
  * `ENABLED (0)`: маркер полностью материализован, юниты активны и симулируются.
  * `DISABLED (1)`: игроки вышли за пределы ближнего радиуса `distanceSPWN`, но ближе `distanceSPWN1`. Симуляция юнитов гарнизона отключается: `_x enableSimulationGlobal false;` (`fn_distance.sqf:60`).
  * `DESPAWN (2)`: игроки покинули пределы `distanceSPWN1`. Гарнизон виртуализируется (сохраняется в переменные массива `garrison`) и физически удаляется из игрового мира (`fn_distance.sqf:93`).
* **[ФАКТ]** При приближении игроков маркер переходит из `DESPAWN` в `ENABLED` (L106-151), запуская спавн-функцию через балансировщик HC `A3A_fnc_scheduler`:
  * Аэродромы: `A3A_fnc_createAIAirplane` (L127).
  * Города: `A3A_fnc_createAICities` (L114).
  * Форпосты/порты: `A3A_fnc_createAIOutposts` (L139).
  * Военные базы: `A3A_fnc_createAIMilbase` (L144).
  * Базы повстанцев: `A3A_fnc_createSDKGarrisons` (L201).

#### 2. Расчет агрессии и генерация атак (`A3A/addons/core/functions/Base/fn_aggressionUpdateLoop.sqf:1-116`):
* **[ФАКТ]** Каждую минуту цикл пересчитывает стеки агрессии `aggressionStackOccupants` и `aggressionStackInvaders` (L22-29).
* **[ФАКТ]** Масштаб сложности балансируется формулой (L43):
  $$\text{A3A\_balancePlayerScale} = \frac{\text{A3A\_activePlayerCount}^{0.8} + 1 + \frac{\text{tierWar}}{4}}{6} \times \frac{\text{A3A\_enemyBalanceMul}}{10}$$
* **[ФАКТ]** Стоимость единицы техники `A3A_balanceVehicleCost = 100 + tierWar * 10;` (L45).
* **[ФАКТ]** Скорость накопления ресурсов атаки и обороны зависит от агрессии:
  $$\text{resRateAtk} = \text{aggroMul} \times \text{balanceResourceRate} \times \frac{\text{A3A\_enemyAttackMul}}{10} / 12$$
* **[ФАКТ]** Когда пул ресурсов атаки `A3A_resourcesAttackOcc > 0` и нет активной крупной атаки (`!bigAttackInProgress`), вызывается `[Occupants] call A3A_fnc_chooseAttack;` (L74-81). Если аэродромы отсутствуют, приток ресурсов штрафуется на 40-80% (L61-62, L89-90).

---

### 2.4. Экономика, людские ресурсы, торговля и логистика

#### 1. Экономический цикл (`A3A/addons/core/functions/init/fn_resourcecheck.sqf:1-339`):
* **[ФАКТ]** Запускается каждые 600 секунд (10 минут, L49).
* **[ФАКТ]** Налоги и доход от городов (L79, L93):
  * Деньги: $\text{resAddCity} = (\text{numCiv} \times (\text{supportReb} / 100)) / 3$. Штрафуется в 2 раза, если город не принадлежит повстанцам (L99), и еще в 2 раза, если радиовышка города под контролем врага (L102).
  * Рекруты (HR): масштабируются от населения через корень: $\text{divider} = 10000 \times \sqrt{\text{numCiv} / 2000}$, скорректированный на `overallHRGain`.
* **[ФАКТ]** Заводы дают пассивный бонус: $+300 \times (1 + 0.25 \times \text{count factories})$ (L58, L149).
* **[ФАКТ]** Морские порты дают бонус к скорости роста поддержки: $+0.5 \times (1 + \text{count seaports})$ (L57).
* **[ФАКТ]** Изменение переменных ресурсов атомарно защищено мьютексом `resourcesIsChanging` (`A3A/addons/core/functions/Base/fn_resourcesFIA.sqf:6-8`), с ограничением лимита HR при активном параметре `limitHR` (L25-28).

#### 2. Покупка техники повстанцев (`A3A/addons/core/functions/REINF/fn_addFIAveh.sqf:1-61`):
* **[ФАКТ]** Проверяет валидность: нахождение в режиме размещения гаража (`HR_GRG_placing`, L8), нахождение под контролем ИИ (L9), врагов ближе 100 м (`A3A_fnc_enemyNearCheck`, L10).
* **[ФАКТ]** Проверяет бюджет: если командующий — сначала списывает деньги фракции `server getVariable "resourcesFIA"`, иначе личные деньги `player getVariable "moneyX"` (L15-28).
* **[ФАКТ]** Запускает подтверждение 3D-позиционирования `HR_GRG_fnc_confirmPlacement` (L61).
* **[ФАКТ]** По завершении размещения (`_fnc_placed`, L33-59): списывает средства, привязывает владельца `_vehicle setVariable ["ownerX", getPlayerUID player, true];` (L43), рандомизирует топливо при отсутствии цистерн в штабе (L50-52), инициализирует технику через `[_vehicle, teamPlayer] call A3A_fnc_AIVehInit;` (L54) и при необходимости добавляет в сохраняемые статики `A3A_fnc_addToStaticsToSave` (L57).

#### 3. Черный рынок и Оружейный дилер (`A3A_hals`, `A3A_scrt`, `A3A_ultimate`):
* **[ФАКТ]** Дилер спавнится через `SCRT_fnc_trader_createTrader` (`A3A/addons/scrt/Trader/fn_trader_createTrader.sqf:1-95`) после выполнения квеста дилера (L18).
* **[ФАКТ]** Каталог оружия строится на базе магазина HALs Store (`Addons/store/config.hpp`), куда через `HALs_store_fnc_addTrader` передаются разрешенные модсеты (`fn_trader_setStockType.sqf:151`).
* **[ФАКТ]** Покупка тяжелой техники черного рынка выполняется через `A3A_fnc_addBlackMarketVeh` (`A3A/addons/core/functions/REINF/fn_addBlackMarketVeh.sqf:1-70`), проверяя дистанцию до дилера `player distance2d traderX <= 50` (L31) и списывая средства по прайс-листу `A3U_fnc_blackMarketVehiclePrice` (L13).

---

### 2.5. Побочные миссии и городские события (Side Missions & Encounters)

* **[ФАКТ]** Генерация миссий управляется через `A3A_fnc_missionRequest` (`A3A/addons/core/functions/Missions/fn_missionRequest.sqf:1-344`).
* **[ФАКТ]** Мьютекс запроса: `waitUntil {isNil "A3A_missionRequestInProgress"}; A3A_missionRequestInProgress = true;` (L8-9).
* **[ФАКТ]** Типы миссий:
  * `"AS"` (Assassination): убийство предателя, офицера, спецназа, засада или босс зомби (`AS_Official`, `AS_Traitor`, `AS_SpecOP`, `AS_Ambush`, `AS_Smasher`, `AS_Zombies`, L29-80).
  * `"CON"` (Conquest): захват аванпоста или военной администрации (`CON_Outpost`, `CON_MilAdmin`, L83-98).
  * `"DES"` (Destroy): уничтожение бронетехники, вертолета, радиовышки, артиллерии (`DES_Vehicle`, `DES_Heli`, `DES_Antenna`, `DES_Artillery`).
  * `"LOG"` (Logistics): доставка припасов, угон грузовиков с боеприпасами, ограбление банка, эвакуация места крушения (`LOG_Ammo`, `LOG_Bank`, `LOG_Crashsite`, `LOG_Helicrash`).
  * `"RES"` (Rescue): освобождение пленных, дезертиров или беженцев (`RES_Prisoners`, `RES_Deserters`, `RES_Refugees`).
  * `"CONVOY"`: перехват колонны снабжения (`fn_convoy.sqf`).
* **[ФАКТ]** Поиск подходящих локаций осуществляется с учетом дистанции от штаба `distanceMission` через функцию `A3A_fnc_findIfNearAndHostile` (L31, L85). Выбранная миссия направляется на исполнение через балансировщик: `[[_site], _missionFunc] remoteExec ["A3A_fnc_scheduler", 2];` (L72).
* **[ФАКТ]** Случайные городские события и энкаунтеры SCRT (`A3A/addons/scrt/Encounter/`): в цикле `encounter_gameEventLoop.sqf` каждые несколько минут разыгрываются сценарии: полицейские перестрелки (`fn_encounter_policeSkirmish.sqf`), освобождение заложников (`fn_encounter_policeHostages.sqf`), колонны беженцев (`fn_encounter_fleeingCivConvoy.sqf`), сброс десанта спецназа (`fn_encounter_SpecOpsAirdrop.sqf`).

---

### 2.6. Маскировка (Undercover), разведданные (Intel) и туман войны

#### 1. Механика маскировки (Undercover):
* **[ФАКТ]** Вход в маскировку проверяется в `A3A_fnc_canGoUndercover` (`A3A/addons/core/functions/Undercover/fn_canGoUndercover.sqf:1-162`). Запрещен при контроле ИИ (L35), в шаблонах Low-Civ / Non-Human (L52), при нахождении в бронежилетах/касках из черного списка `allArmoredHeadgear`, вражеской униформе, вооружении в руках или нахождении в запрещенном транспорте.
* **[ФАКТ]** Активация (`A3A/addons/core/functions/Undercover/fn_goUndercover.sqf:1-100`): устанавливает `player setCaptive true;` (L62) и генерирует локальное событие `[CBA_EVENT_CLIENT_UNDERCOVER_CHANGED, [true]] call FUNCMAIN(triggerLocalEvent);` (L81).
* **[ФАКТ]** Цикл срыва (L83-339): ежесекундно проверяет съезд с дороги при высокой агрессии врага, приближение к КПП и базам `_secureBases` ближе 50-100 м, компрометацию транспорта `_veh getVariable ["A3A_reported", false]`, установку взрывчатки (`ace_explosives_place`), стрельбу (`FiredMan`, `fn_initClient.sqf:207`) или обыск тел противника (`InventoryOpened`, `fn_initClient.sqf:232`). При срыве выполняет `player setCaptive false;` и триггерит `CBA_EVENT_CLIENT_UNDERCOVER_CHANGED` с аргументом `false`.

#### 2. Разведданные (Intel) и осведомленность о штабе:
* **[ФАКТ]** Обыск документов и ноутбуков (`A3A/addons/core/functions/Intel/`): функции `fn_searchIntelOnDocument.sqf`, `fn_searchIntelOnLaptop.sqf`, `fn_searchIntelOnLeader.sqf` с вероятностью раскрывают позиции вражеских минных полей, состав гарнизона, тайминги предстоящих атак или радиоперехваты.
* **[ФАКТ]** Осведомленность врага о базе повстанцев хранится в переменных `A3A_curHQInfoOcc` и `A3A_curHQInfoInv` (`fn_resourcecheck.sqf:217-220`). Если значение достигает 1.0, враг планирует операцию уничтожения штаба `A3A_fnc_attackHQ`.

#### 3. Туман войны (Fog of War / Hide Enemy Markers):
* **[ФАКТ]** Если включен параметр `hideEnemyMarkers`, маркеры баз и застав противника скрываются: создается дубликат с префиксом `"Dum" + _marker`, альфа которого выставляется в 0 (`A3A/addons/ultimate/functions/zones/fn_revealZone.sqf:24-28`).
* **[ФАКТ]** Раскрытие зон происходит через перехват радиоданных, патрулирование вблизи (`A3U_fnc_revealZonesDistance`) или документы: маркер добавляется в массив `revealedZones pushBackUnique _marker; publicVariable "revealedZones";` (L29-30) с отрисовкой на карте через `A3A_fnc_mrkUpdate`.

---

### 2.7. Действия UI игрока до серверных мутаций

```mermaid
sequenceDiagram
    autonumber
    participant UI as Клиентский интерфейс (Диалог/Карта)
    participant Act as Контекстное действие (fn_addFIAveh / FastTravel)
    participant Srv as Сервер (fn_resourcesFIA / fn_markerChange)
    participant Net as Сетевая среда (publicVariable / remoteExec)

    UI->>Act: Клик игрока в GUI (например, "Купить транспорт")
    Note over Act: Локальная предварительная проверка: дистанция до врагов, права, баланс денег
    Act->>UI: Запуск интерактивного размещения (HR_GRG_confirmPlacement)
    UI-->>Act: Координаты подтверждены игроком
    Act->>Srv: [0, -Cost] remoteExec ["A3A_fnc_resourcesFIA", 2]
    Note over Srv: Серверная валидация: мьютекс resourcesIsChanging, проверка отрицательного баланса
    Srv->>Srv: server setVariable ["resourcesFIA", newBalance, true]
    Srv->>Net: CBA_EVENT_SERVER_RESOURCE_CHANGE
    Srv-->>UI: Оповещение командующего [petros, "income", text] remoteExec ["A3A_fnc_commsMP"]
    Act->>Act: [_vehicle, teamPlayer] call A3A_fnc_AIVehInit (Локальная инициализация + broadcast)
```

1. **Инициирование в GUI**: игрок вызывает действие из меню базы (например, `A3A_BuyVehicleDialog`, `fn_initClient.sqf:535`).
2. **Клиентская валидация**: скрипт покупки (`fn_addFIAveh.sqf:7-28`) валидирует локальные условия (игрок не управляет ботом, рядом нет врагов через `A3A_fnc_enemyNearCheck`, на личном счету или счете фракции достаточно денег).
3. **Ghost-размещение**: активируется система `HR_GRG_fnc_confirmPlacement` — игрок позиционирует 3D-модель в пределах базы.
4. **Серверная транзакция**: коллбэк размещения вызывает `remoteExec` на сервер: `[0, -_cost] remoteExec ["A3A_fnc_resourcesFIA", 2];` (`fn_addFIAveh.sqf:39`).
5. **Серверная валидация и мутация**: сервер захватывает мьютекс `resourcesIsChanging`, проверяет `isNil "_resourcesFIA"` (`fn_resourcesFIA.sqf:9-11`), модифицирует `server getVariable "resourcesFIA"`, сбрасывает мьютекс и рассылает обновленное состояние клиентам через `publicVariable` (L30-32).

---

## 3. Точки расширения данных (Data-Driven Extension Points)

### 3.1. Разрешение mapInfo (Map Metadata Resolution)
* **[ФАКТ]** Функция `A3A_fnc_getMapInfo` (`A3A/addons/core/functions/init/fn_getMapInfo.sqf:1-4`) реализует строгую иерархию поиска:
  ```sqf
  private _mapInfo = missionConfigFile/"A3A"/"mapInfo"/toLower worldName;
  if (!isClass _mapInfo) then {_mapInfo = configFile/"A3A"/"mapInfo"/toLower worldName};
  _mapInfo;
  ```
  **[ВЫВОД]** Настройки карты из `description.ext` файла миссии (`missionConfigFile`) обладают абсолютным приоритетом над конфигурациями аддона `A3A_maps` (`configFile`).
* **[ФАКТ]** Структура `mapInfo.hpp` (`A3A/addons/maps/Antistasi_Altis.Altis/mapInfo.hpp:2-30`) задает:
  * Массив населения городов `population[] = {{"TownName", count}, ...};` (L3-5).
  * Координаты вышек радиосвязи `antennas[]` и их черный список `antennasBlacklistIndex[]` (L7-10).
  * Координаты отделений банков `banks[]` (L11-13).
  * Классы заправок `fuelStationTypes[]` (L17-19).
  * Координаты администраций `milAdministrations[]` (L20-22).
  * Климатическую зону `climate = "arid";` (L23) и доступные объекты строительства `buildObjects[]` (L24-29).

---

### 3.2. Шаблоны и фракции (Templates / Factions Engine)
* **[ФАКТ]** Загрузка фракций выполняется изолированно через `A3A_fnc_loadFaction` (`A3A/addons/core/functions/Templates/fn_loadFaction.sqf:1-89`).
* **[ФАКТ]** Функция создает песочницу — локальный хэшмап `_dataStore = createHashMap;` (L21) и внедряет вспомогательные замыкания:
  * `_fnc_saveToTemplate`: сохранение скаляров и массивов в шаблон (L23-27).
  * `_fnc_saveUnitToTemplate`: регистрация унифицированного определения юнита (снаряжение, трейты, характеристики) (L51-55).
  * `_fnc_generateAndSaveUnitToTemplate`: автоматическая компиляция вариаций лоадаутов через билдер `A3A_fnc_loadout_builder` (L57-64).
* **[ФАКТ]** Скрипт шаблона компилируется: `call compile preprocessFileLineNumbers _x;` (L85), заполняя хэшмап, который затем записывается в глобальные переменные фракций:
  * `A3A_faction_occ` — Оккупанты (BLUFOR / Оборона правительства).
  * `A3A_faction_inv` — Захватчики (OPFOR / Вторжение).
  * `A3A_faction_reb` — Повстанцы (Greenfor / Игроки).
  * `A3A_faction_civ` — Гражданские.
  * `A3A_faction_riv` — Соперники (Rivals / Независимый криминалитет).
* **[ФАКТ]** Доступ к полям фракций унифицирован макросами `common.inc` (`A3A/addons/core/Includes/common.inc:9-13`):
  ```sqf
  #define Faction(SIDE) (switch SIDE do {case west:{A3A_faction_occ}; case east:{A3A_faction_inv}; case resistance:{A3A_faction_reb}; case civilian:{A3A_faction_civ}; case opfor:{A3A_faction_riv}; ...})
  #define FactionGet(FAC, VAR) (A3A_faction_##FAC get VAR)
  ```

---

### 3.3. Параметры кампании и совместимость с модами

* **[ФАКТ]** Параметры кампании объявляются в `A3A/addons/core/Params.hpp` и `A3A/addons/ultimate/params/CfgParams.hpp`.
* **[ФАКТ]** Динамическая загрузка (`A3A/addons/core/functions/init/fn_setGameParameters.sqf:41-49`):
  Сервер считывает все подклассы `configFile >> "A3A" >> "Params"`, формирует хэшмап `GVAR(gameParameters)` со значениями по умолчанию и типами конвертации, а затем записывает каждое значение в `missionNamespace` с широковещательной рассылкой (`publicVariable`).
* **[ФАКТ]** Детекция модов и DLC (`A3A/addons/core/functions/ModsAndDLC/`):
  Проверяются флаги активных расширений: `A3A_hasACE`, `A3A_hasACEMedical`, `A3A_hasTFAR`, `A3A_hasTFARBeta`, `A3A_hasACRE`, `A3A_hasZen`. На их основе активируются альтернативные ветки кода (например, подавление встроенной медицины Antistasi в пользу ACE Medical в `fn_initACEUnconsciousHandler.sqf`).

---

### 3.4. Событийная шина CBA и архитектура экстендеров (A3UExtender)

* **[ФАКТ]** Полный список событий и макросов зарегистрирован в `A3A/addons/core/Includes/cba_events.hpp:1-745`. Проект полностью стандартизирован на API событий CBA:
  * Подписка: `A3A_fnc_addEventHandler` (`CBA_fnc_addEventHandler`).
  * Локальный вызов: `A3A_fnc_triggerLocalEvent` (`CBA_fnc_localEvent`).
  * Глобальный вызов: `A3A_fnc_triggerGlobalEvent` (`CBA_fnc_globalEvent`).
  * Целевой вызов на конкретную машину: `A3A_fnc_triggerTargetEvent` (`CBA_fnc_targetEvent`).
* **[ФАКТ]** Детекция внешних модов-расширений (`A3A/addons/core/functions/init/fn_initExtenderDetection.sqf:24-82`):
  Сервер сканирует `configFile >> "CfgPatches"`, ищет аддоны, чьи `requiredAddons` пересекаются со списком аддонов A3A (L41-43), исключая внутренние компоненты самого Antistasi (L24-39).
* **[ФАКТ]** Проверка совместимости экстендеров (`A3A/addons/core/functions/init/fn_validateExtenderCompat.sqf:27-96`):
  * Мод обязан содержать свойство `A3A_compatibility = {MAJOR, MINOR};` в своем `CfgPatches` (L58, L67-72).
  * Статусы совместимости: `0 = compatible`, `1 = incompatible`, `2 = warning`.
  * **[ФАКТ]** Строгие лимиты экстендера:
    1. Если заявленный `_major > MAJOR` — фатальная несовместимость (L77-79).
    2. Если заявленный `_minor > MINOR` — фатальная несовместимость (L81-83).
    3. Если заявлена совместимость только с мажорной версией (`_minor == 0` при `MINOR > 0`) — предупреждение (статус 2, L85-87).
    4. Если `_compatVersion < _ourVersion` — фатальная несовместимость (статус 1, L89-91).
    **[ВЫВОД]** Архитектура A3UExtender блокирует запуск модов, скомпилированных под более старые минорные версии (например, экстендер для 12.1 пометится как несовместимый в версии 12.2).

---

## 4. Персистентность, версионирование и архитектурные зацепления

### 4.1. Формат сохранений и миграция версий
* **[ФАКТ]** Хранилище: по умолчанию используется `missionProfileNamespace` (если поддерживается и включен `useNewNamespace`), либо `profileNamespace` (`fn_initServer.sqf:118`, `fn_saveLoop.sqf:39`).
* **[ФАКТ]** Все данные кампании упаковываются в один Hashmap `A3A_saveDataHM` под ключом `format ["A3A_saveData_%1", _campaignID]` (`fn_saveLoop.sqf:600`).
* **[ФАКТ]** Миграция устаревших сохранений:
  В `fn_initServer.sqf:121-127` и `fn_loadServer.sqf:13-20`: если `A3A_saveDataHM` отсутствует при попытке загрузки, система определяет, что это сохранение старого формата (где переменные писались разрозненно в корень `profileNamespace`), генерирует новый UUID кампании, переносит данные и планирует удаление устаревших ключей после успешного сохранения.

---

### 4.2. Архитектурные зацепления и связность (Coupling)
1. **[ВЫВОД] Зацепление через глобальные переменные (God-State Anti-pattern)**:
   Ключевые массивы и структуры (`markersX`, `citiesX`, `airportsX`, `sidesX`, `garrison`, `jna_dataList`, `server`, `tierWar`, `resourcesFIA`, `hr`) объявлены в глобальном пространстве имен. Десятки функций читают и мутируют их напрямую в обход сервисных геттеров/сеттеров, создавая риск гонок при параллельном выполнении.
2. **[ВЫВОД] Жесткая привязка к сущности Петроса (`petros`)**:
   Юнит `petros` является синглтоном лидера повстанцев. Множество подсистем (радиопереговоры, запросы миссий `fn_missionRequest.sqf:16`, диалоги, расчет дистанций) напрямую проверяют `leader group petros == petros`. Если юнит уничтожен или десинхронизирован, критические подсистемы миссии блокируются.
3. **[ВЫВОД] Двусторонняя связность Core и Ultimate/SCRT**:
   Хотя `ultimate` и `scrt` вынесены в отдельные аддоны, `A3A_core` содержит прямые хардкод-вызовы функций из этих пространств имен (например, `A3A/addons/core/functions/init/fn_initServer.sqf:329-330` напрямую вызывает `SCRT_fnc_rivals_activityUpdateLoop` и `SCRT_fnc_rivals_eventLoop`, а `fn_initServer.sqf:412` напрямую вызывает `A3U_fnc_initZones`). Пакет `core` не может функционировать без `scrt` и `ultimate`.

---

## 5. Подозрительные участки исходного кода (Potential Static Defects)

Ниже перечислены потенциальные дефекты, строго локализованные по файлам и строкам. Они классифицированы как потенциальные проблемы логики в исходном коде, а не как подтвержденные рантайм-сбои:

1. **Опечатка в условии проверки изменения ресурсов повстанцев**:
   * **Локация**: `A3A/addons/core/functions/Base/fn_resourcesFIA.sqf:47`
   * **Фрагмент кода**:
     ```sqf
     switch (true) do {
         case ((_hr != 0) && {_resourcesFIA != 0}): { ... };
         case (_hr != 0): { ... };
         case (_resourcesFIA != 5): {
             _textX = format [localize "STR_comms_res_FIA_3", ...];
         };
     };
     ```
   * **[ФАКТ]** В строке 47 написано `case (_resourcesFIA != 5):` вместо `!= 0`.
   * **[ВЫВОД]** Если `_resourcesFIA == 5` при `_hr == 0`, переменная `_textX` останется пустой строкой `""`, и в строке 52 сработает досрочный выход `if (_textX isEqualTo "") exitWith {};`. Командующий не получит уведомление об изменении ресурсов ровно на 5 единиц.

2. **Безусловное подавление сообщений при случайном выборе миссии**:
   * **Локация**: `A3A/addons/core/functions/Missions/fn_missionRequest.sqf:11-15`
   * **Фрагмент кода**:
     ```sqf
     if(isNil "_type" || {!(isNil "_type") && (_type isEqualTo "RAN")}) then {
         private _types = ["CON","DES","LOG","SUPP","RES","CONVOY"];
         _type = selectRandom (_types - A3A_activeTasks);
         _silent = !(_type isEqualTo "RAN");
     };
     ```
   * **[ФАКТ]** В строке 13 переменная `_type` перезаписывается конкретным строковым типом (`"CON"`, `"DES"` и т.д.). В строке 14 выражение `!(_type isEqualTo "RAN")` вычисляется уже над новым значением и гарантированно возвращает `true`.
   * **[ВЫВОД]** Флаг `_silent` всегда принудительно выставляется в `true`, подавляя все уведомления и чат Петроса (`STR_chats_mission_request_already_type`), даже если игрок запросил случайную миссию через диалоговое окно.

3. **Зависание маркера при раннем захвате стратегических объектов**:
   * **Локация**: `A3A/addons/core/functions/Base/fn_markerChange.sqf:9-10`
   * **Фрагмент кода**:
     ```sqf
     if ((_winner == teamPlayer) and (_markerX in airportsX) and (tierWar < 3)) exitWith {};
     if ((_winner == teamPlayer) and (_markerX in milbases) and (tierWar < 3)) exitWith {};
     if (_markerX in markersChanging) exitWith {};
     markersChanging pushBackUnique _markerX;
     ```
   * **[ФАКТ]** Если игроки захватывают аэродром или военную базу на военном уровне `tierWar < 3`, функция досрочно завершается без очистки флага или смены стороны.
   * **[ВЫВОД]** Триггер захвата флага на клиенте может остаться деактивированным, а гарнизон перейдет в неопределенное состояние между сторонами, пока уровень войны не достигнет 3.

4. **Полное открытие CfgRemoteExec при отсутствии движкового вайтлистинга**:
   * **Локация**: `A3A/addons/maps/MissionDescription/CfgRemoteExec.hpp:4, 12`
   * **Фрагмент кода**:
     ```cpp
     class Functions { mode = 2; jip = 1; allowedTargets = 0; };
     class Commands { mode = 2; jip = 1; allowedTargets = 0; };
     ```
   * **[ФАКТ]** Параметры `mode = 2` разрешают удаленный вызов любых скриптовых команд и функций Arma 3 с клиентов на сервер и между клиентами.
   * **[ВЫВОД]** Архитектура не имеет движкового барьера против выполнения произвольного вредоносного SQF-кода в мультиплеере при наличии уязвимостей в сторонних скриптах или инъекциях кода.

5. **Потенциальное состояние гонки при добавлении администратора в список членов**:
   * **Локация**: `A3A/addons/core/functions/init/fn_initClient.sqf:450-451`
   * **Фрагмент кода**:
     ```sqf
     membersX pushBack (getPlayerUID player);
     publicVariable "membersX";
     ```
   * **[ФАКТ]** Клиент локально модифицирует массив `membersX` и публикует его через `publicVariable` без синхронизации или подтверждения сервером. В комментариях авторов (L450) зафиксировано: `potential race condition`.

---

## 6. Чек-лист покрытия и список непрочитанных компонентов

### 6.1. Чек-лист покрытия функциональных областей
- [x] **Модульные границы пакетов**: исследованы `core`, `maps`, `ultimate`, `scrt`, `hals`, `gui`, `logistics`, `zeus`, `garage`, `jeroen_arsenal`, `patcom`, `events`, `config_fixes`, `main_menu`.
- [x] **Инициализация и XEH**: изучены `initPreJIP.sqf`, `CfgEventHandlers.hpp`, `CfgFunctions.hpp`, `initSetupMonitor.fsm`.
- [x] **Маршруты Server / Client / HC**: детально прослежены в `fn_initServer.sqf`, `fn_initClient.sqf`, `fn_addHC.sqf`.
- [x] **Циклы планировщика**: покрыты `distance`, `resourcecheck`, `aggressionUpdateLoop`, `garbageCleanerTracker`, `despawnQueueProcessor`, `saveLoop`.
- [x] **Сетевые соглашения и RPC**: изучены `CfgRemoteExec.hpp`, `fn_scheduler.sqf`, соглашения `publicVariable`.
- [x] **Цепочка инициализации/сохранения/загрузки**: проанализированы `fn_saveLoop.sqf`, `fn_loadServer.sqf`, `fn_loadStat.sqf`.
- [x] **Цепочка захвата локаций**: исследованы `fn_markerChange.sqf`, `fn_tierCheck.sqf`, `fn_citySupportChange.sqf`.
- [x] **Цепочка ИИ-командующего и атак**: прослежены `fn_aggressionUpdateLoop.sqf`, `fn_chooseAttack.sqf`, `fn_singleAttack.sqf`.
- [x] **Цепочка экономики и логистики**: исследованы `fn_resourcecheck.sqf`, `fn_resourcesFIA.sqf`, `fn_addFIAveh.sqf`, `A3A_logistics`.
- [x] **Цепочка побочных миссий**: изучены `fn_missionRequest.sqf`, модули `Missions/`, энкаунтеры `SCRT_fnc_encounter_*`.
- [x] **Цепочка маскировки и тумана войны**: проанализированы `fn_canGoUndercover.sqf`, `fn_goUndercover.sqf`, `fn_revealZone.sqf`.
- [x] **Точки расширения**: исследованы `fn_getMapInfo.sqf`, `fn_loadFaction.sqf`, `fn_setGameParameters.sqf`, `fn_initExtenderDetection.sqf`, `fn_validateExtenderCompat.sqf`, `cba_events.hpp`.
- [x] **Подозрительный код**: локализованы и задокументированы точные строковые дефекты.

---

### 6.2. Список непрочитанных файлов (Out of Scope / Unread)
Ввиду огромного объема репозитория (>1500 SQF/конфигурационных файлов) детальный построчный анализ следующих компонентов не проводился:
1. **Индивидуальные шаблоны фракций** (`A3A/addons/core/Templates/Templates/`): сотни файлов экипировки конкретных армий (3CB, RHS, CUP, VN) не исследовались индивидуально; изучен только загрузчик и механизм их парсинга (`fn_loadFaction.sqf`).
2. **Конкретные конфигурации миссий карт** (`A3A/addons/maps/Antistasi_*.*/`): кроме референсного шаблона `Antistasi_Altis.Altis` остальные 50+ папок островов исследовались на уровне наличия файлов, но их бинарные/текстовые `mission.sqm` и навигационные массивы `navGrid.sqf` не исследовались.
3. **FSM конвоев и траекторий** (`A3A/addons/core/FSMs/ConvoyTravel.fsm`, `ConvoyTravelAir.fsm`, `DriveAlongPath.fsm`): исследовались только декларации в `CfgFunctions.hpp`.
4. **Вспомогательные утилиты сборки и валидации** (`Tools/Builder`, `Tools/sqfvalidator`, `Tools/csvparser`): не относятся к исполняемому рантайму аддона в среде Arma 3.
5. **Файлы локализации** (`Stringtable.xml` во всех аддонах): текстовые переводы строк исключены из архитектурного рассмотрения.
