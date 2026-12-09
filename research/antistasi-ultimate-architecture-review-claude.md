# Инициализация миссии и архитектура save/load (Antistasi Ultimate v12.2.0)

Пути указаны от `A3A\addons\`. Файлы я только читал, ничего не запускал и не менял.

## 1. Что видно в коде

### 1.1 Регистрация функций

- **Core.** `core\config.cpp:45-67` подключает `CfgFunctions.hpp` в `class CfgFunctions`. Если собрано с `__A3_DEBUG__`, то вместо него регистрируются `prepFunctions` (preInit) и `runPostInitFuncs` (postInit) (`core\config.cpp:55-64`), а `CfgFunctions.hpp` включается внутрь `class A3A` (`core\config.cpp:51-53`).
- **Единственный preInit в core:** `class initPreJIP { preInit = 1; }` (`core\CfgFunctions.hpp:418`). Core-функций с `postInit = 1` нет, `//class postInit {}` закомментирован (`core\CfgFunctions.hpp:892`).
- **Сохранение.** Группа `class Save` (`core\CfgFunctions.hpp:632-654`) содержит: `collectSaveData`, `deleteSave`, `loadPlayer`, `loadServer`, `savePlayer`, `generateSaveID`, `getObjectSaveData`, `getStatVariable`, `loadStat`, `returnSavedStat`, `setStatVariable`, `savePlayerStat`, `retrievePlayerStat`, `saveLoop`, `writebackSaveVar` и другие.
- **Точки входа.** `initServer` и `initClient` зарегистрированы в `core\CfgFunctions.hpp:400,402`. `initVarCommon` и `initVarServer` зарегистрированы в `core\CfgFunctions.hpp:422-423`.
- **Плагин A3U.**
  - `ultimate\CfgEventHandlers.hpp:33-36` ставит `Extended_PreInit_EventHandlers → call A3U_fnc_init`.
  - `ultimate\CfgEventHandlers.hpp:27-31` ставит `Extended_PostInit_EventHandlers → call A3U_fnc_postInit`.
  - `A3U_fnc_init` вызывает `A3U_fnc_settings` и создаёт `interactionConditions` (`ultimate\functions\init\fn_init.sqf:3-5`).
  - `A3U_fnc_postInit` регистрирует условия взаимодействия (`ultimate\functions\init\fn_postInit.sqf:3-21`).
  - Они зарегистрированы в `ultimate\CfgFunctions.hpp:34-42`.
- **Прочие postInit.** Это `garage\CfgFunctions.hpp:99` и `hals\Addons\{money,store}\functions.cpp:6` (`initModule`). У плагинов `trader_selling`, `tracklist_editor`, `cleanup_oldsaves` и других есть собственные XEH `serverInit`/`clientInit`/`init`.
- **Заметка из комментария.** `core\CfgFunctions.hpp:1` предупреждает, что preInit/postInit выполняются в КАЖДОЙ миссии, поэтому их надо использовать осторожно.

### 1.2 Миссионные entry-скрипты

Миссии лежат в `maps\Antistasi_*`, их десятки. Их `initServer.sqf` и `initPlayerLocal.sqf` читал только Altis. Остальные я не открывал и не сравнивал.

- `maps\Antistasi_Altis.Altis\initServer.sqf:1` содержит `call A3A_fnc_initServer;`.
- `maps\Antistasi_Altis.Altis\initPlayerLocal.sqf:1` содержит `_this spawn A3A_fnc_initClient;`.
- `description.ext` Altis (строки 1-29) подтягивает `..\missionDescription\master.hpp`, `CfgNotifications` и `CfgDebriefing`. Блока с `CfgFunctions` там нет.

### 1.3 Поток инициализации

**1) preInit, на всех машинах.** `A3A_fnc_initPreJIP` (`core\functions\init\fn_initPreJIP.sqf`):
- Если в миссии есть `CfgFunctions/A3A`, это старая немодовая миссия. Выводится предупреждение и функция выходит (`:36-39`).
- Если нет `missionConfigFile/A3A`, это не Antistasi-миссия, и функция выходит (`:42-44`).
- Проверяется совместимость версии миссии и мода (`:47-53`).
- Вызываются `A3A_fnc_uintToHexGenTables` и `A3A_fnc_shortID_init` (`:57-58`).

**2) Сервер: `A3A_fnc_initServer`** (`core\functions\init\fn_initServer.sqf`):
- Читается `LogLevel` и публикуются `logLevel` и `A3A_logDebugConsole` (`:5-6`). Затем публикуется версия сервера (`:10`).
- Выходы: pre-mod миссия (`:15`) и `A3A_fnc_modBlacklist` (`:16`).
- Скрываются HQ-объекты (`:22-26`), вызывается `enableSaving [false,false]` (`:34`).
- Вызываются `initVarCommon` и `initZones` (`:44-45`).
- Запускается FSM `initSetupMonitor.fsm` (`:48`).
- Фоновая подготовка (`:52-72`): `loadNavGrid`, `addNodesNearMarkers`, preload JNA, `patrolInit`. В конце ставится `A3A_backgroundInitDone = true` (`:69`).
- **Ожидание выбора сейва:** `waitUntil {!isNil "A3A_saveData"}` (`:77`).
- После этого последовательно (`:79-95`):
  - `A3A_startupState = "starting"`.
  - `setGameParameters` с параметрами из сейва.
  - Событие `CBA_EVENT_SERVER_STARTUP`.
  - `jn_fnc_arsenal_init` для `boxX`.
  - `A3A_fnc_initVarServer [A3A_saveData]`.
- Ветвление по `A3A_saveData get "startType"` (`:111-197`):
  - `!= "new"` (`:112-133`): строится `A3A_saveTarget = [serverID, campaignID, worldName]`, из `profileNamespace` или `missionProfileNamespace` читается `A3A_saveDataHM`, затем вызывается `A3A_fnc_loadServer`.
  - Если `A3A_saveDataHM` не существует, это старый формат сейва. Генерируется новый ID через `generateSaveID`, а старый ID кладётся четвёртым элементом `A3A_saveTarget` (`:124-127`).
  - `new` (`:134-197`): `initGarrisons`, начальное заполнение арсенала из `initialRebelEquipment`, `relocateHQObjects`.
- Для startType, отличного от `"load"`, создаётся новый campaign ID и `A3A_saveTarget` (`:199-209`).
- Пост-загрузка:
  - Список членов (`:213-253`).
  - Вызываются `initSupports`, `generateRebelGear`, `createPetros` (`:257-263`).
  - Навешиваются mission event handlers (`:270-311`).
  - Ставятся `serverInitDone = true` и `A3A_startupState = "completed"` (`:314-316`).
  - Событие `CBA_EVENT_SERVER_INIT_DONE` (`:320`).
- Запускаются циклы (`:324-333`).
- `savingServer = false` включает сохранение (`:335`).
- Autosave-цикл (`:338-350`):
  - Ждёт `autoSaveInterval`.
  - Проверяет `autoSave` и наличие игроков, текущих или на прошлой итерации.
  - Вызывает `remoteExecCall ["A3A_fnc_saveLoop", 2]`.
- В конце вызывается `A3U_fnc_initZones` (`:412`).

**3) Выбор сейва → `A3A_saveData`.**
- `fn_startGame` (`core\functions\init\fn_startGame.sqf`) проверяет, что вызвал его владелец `A3A_setupPlayer` (`:4-6`). Затем конвертирует `params` в HashMap (`:12-14`) и присваивает `A3A_saveData = _saveData` (`:17`). Это и разблокирует `waitUntil` в `initServer`.
- Вызов `[_autoLoadData] call A3A_fnc_startGame` есть в `core\FSMs\initSetupMonitor.fsm:586`. Условие `!(isNil "A3A_saveData")` — в `:344`.
- Остальные ветки FSM и UI выбора сейва я не читал.

**4) Клиент: `A3A_fnc_initClient`** (`core\functions\init\fn_initClient.sqf`):
- Вызывается из `initPlayerLocal.sqf:1`.
- На не-сервере вызывает `initVarCommon`, preload JNA, для HC — `patrolInit` и `loadNavGrid` (`:43-59`).
- Ждёт `initZonesDone` (`:73`), сверяет версии клиента и сервера (`:75-78`).
- Показывает статус запуска, пока `A3A_startupState != "completed"` (`:81-88`).
- Headless-клиент регистрируется через `A3A_fnc_addHC` и выходит (`:108-111`).
- Дальше настраивается игрок: EH, действия на `boxX`/`flagX`/`vehicleBox`/`mapX` (`:508-583`).
- `[] spawn A3A_fnc_createDialog_shouldLoadPersonalSave` (`:608`) запускает загрузку личного сейва.
- Затем `initClientDone = true` (`:656`).
- Клиент отвечает на запрос сервера о плагинных данных игрока через `CBA_EVENT_SERVER_PLAYER_SAVE` (`:689-699`).
- Событие `CBA_EVENT_CLIENT_INIT_DONE` отправляется последним (`:703`).

### 1.4 Save

**Триггеры `A3A_fnc_saveLoop`:**
- Autosave (`fn_initServer.sqf:346`).
- Диалог `A3A_fnc_persistentSave` (`core\functions\Dialogs\fn_persistentSave.sqf:8`). Там же `savePlayer` для вызвавшего игрока (`:23`).
- `onPlayerDisconnect` вызывает `savePlayer` с флагом `false` (`core\functions\Base\fn_onPlayerDisconnect.sqf:37`).

**Работа `saveLoop`** (`core\functions\Save\fn_saveLoop.sqf`):
- Только на сервере (`:5-7`). Если нет возможности suspend, делает `spawn` (`:10`).
- Блокировка через `savingServer` (`:12-13`).
- Событие `CBA_EVENT_SERVER_GAME_SAVE` собирает плагинные данные, затем они становятся `compileFinal` (`:20-30`).
- Выбирается пространство имён: `profileNamespace` для старого серверного ID или `missionProfileNamespace`, если `serverID` равен `false` (`:36-39`).
- Создаётся временный `A3A_saveDataHM` (`:42-44`).
- Рассылается запрос игрокам с UUID. Ожидание таймаут `GVAR(saveWaitClientDataTimeout)`, затем `savePlayer` (`:48-105`).
- Данные игроков пишутся через `savePlayerStat` (`:121-130`).
- Список кампаний `antistasiUltimate2SavedGames` обновляется (`:134-137`).
- Каждая переменная пишется через `A3A_fnc_setStatVariable`. В неё входят params, name, factions, DLC, addonVics, version, saveTime, membersX, mrkSDK и mrkCSAT, посты, garrison/wurzelGarrison, mines, статики и конструкции, `jna_dataList`, агрессия, ресурсы врага, HQKnowledge и `saveDataPlugins` (`:144-597`).
- Финал: `_namespace setVariable [format ["A3A_saveData_%1", _campaignID], A3A_saveDataHM]` (`:600`), затем `saveMissionProfileNamespace` или `saveProfileNamespace` (`:602`).
- Событие `CBA_EVENT_SERVER_GAME_SAVED` (`:605`).

**Хранилище:**
- `setStatVariable` (`fn_setStatVariable.sqf:9-11`): если игра уже стартовала и `_final` не задан, пишет во временный `A3A_saveDataHM`.
- Иначе он пишет прямо в HashMap в namespace (`:15-18`), так что до старта игры данные уходят в профиль напрямую.
- Формат сейва: один HashMap `A3A_saveData_<campaignID>` в `profileNamespace` или `missionProfileNamespace` (`fn_saveLoop.sqf:600`).

### 1.5 Load

- `getStatVariable` вызывает `returnSavedStat`, затем `loadStat` (`fn_getStatVariable.sqf:1-4`).
- `returnSavedStat` (`fn_returnSavedStat.sqf:11-35`) читает в таком порядке:
  1. `A3A_saveDataHM`.
  2. HashMap в `missionProfileNamespace` при `serverID == false`.
  3. Старые отдельные переменные `<var><campaignID>` в `missionProfileNamespace` (`:21`).
  4. Для не-`false` serverID — HashMap в `profileNamespace`.
  5. Старые переменные формата `var+serverID+campaignID+"Antistasi"+worldName` в `profileNamespace` (`:32`).
- `loadStat` содержит `specialVarLoads` и `switch` по именам переменных (`fn_loadStat.sqf:27-50`). Для `version`, `mrkSDK`, `hr`, `dateX`, `weather` и других есть особая логика. Остальное я не читал.
- `A3A_fnc_loadServer` (`fn_loadServer.sqf`) работает только на сервере (`:4`):
  - Плагинные данные (`:10-27`).
  - Последовательно вызывает `getStatVariable` для списка из ~55 имён (`:35-97`).
  - `publicVariable` для постов, блокпостов, `revealedZones` и других (`:99-109`).
  - Восстанавливает `unlocked*` по `jna_dataList` через `unlockEquipment` (`:114-127`).
  - Обновляет маркеры через `A3U_fnc_mrkUpdateBulk` (`:142-144`).
  - Вызывает `calculateAggression` и `rivals_calculateActivity` (`:158-159`).
  - Если нет `usesWurzelGarrison`, создаёт гарнизоны заново (`:173-183`).
  - Заполняет `A3A_playerSaveData` по `savedPlayers` (`:186-197`).
  - Ставит `statsLoaded = 0` (`:203`).
- Личный сейв игрока: клиент вызывает `createDialog_shouldLoadPersonalSave`, который делает `remoteExecCall` на `A3A_fnc_loadPlayer` на сервере (`core\functions\Dialogs\fn_createDialog_shouldLoadPersonalSave.sqf:20`).

## 2. Выводы (не проверено напрямую)

- Заявленный порядок «preInit → initServer/initPlayerLocal» следует из того, что `initPreJIP` описан как pre-JIP, а entry-файлы миссии вызывают `initServer`/`initClient`. Порядок самого движка Arma я не проверял.
- `A3A_saveData` — это общий сигнал между UI выбора сейва (FSM плюс `startGame`) и `initServer`. Полный путь выбора (диалоги, импорт, `collectSaveData`) я не читал, поэтому могу только предположить, что он наполняется там.
- Формат сейва двойной: единый HashMap плюс поддержка старых отдельных переменных. Похоже, что `saveLoop` всегда пишет новый формат, а `returnSavedStat` оставлен для миграции. Это следует из кода, но миграцию целиком я не прослеживал.
- `A3A_saveDataHM` на загрузке и в `saveLoop` — один и тот же объект. Поэтому после загрузки запись идёт сразу в него, а в `profileNamespace` попадает только при сохранении. Это моя интерпретация условия в `setStatVariable`.
- Комментарий `// Not currently used by loadServer due to timing bugs` у `tasks` (`fn_saveLoop.sqf:477`) и сам `tasks` в списке загрузки (`fn_loadServer.sqf:87`) расходятся. Что фактически делает `loadStat` для `tasks`, я не смотрел.

## 3. Не прочитано

- `fn_initVarCommon.sqf`, `fn_initVarServer.sqf` и загрузка шаблонов фракций.
- `fn_collectSaveData.sqf`, `fn_savePlayer.sqf`, `fn_loadPlayer.sqf`, `fn_deleteSave.sqf`, `fn_writebackSaveVar.sqf`.
- Тело `loadStat` после `:132`.
- Прочие XEH плагинов (`cleanup_oldsaves` и др.) и логика `garage`/`hals`.
- `initServer.sqf` и `initPlayerLocal.sqf` остальных карт.
# Antistasi Ultimate v12.2.0: игровой мир и AI (только чтение)

Пути указаны относительно `A3A/addons/core/functions/`. Пометки: **[F]** — прочитано в коде, **[I]** — мой вывод, в игре не проверялся.

## 1. Точка входа и циклы

- **[F]** `init/fn_initServer.sqf:111-137`: если `startType != "new"`, вызывается `A3A_fnc_loadServer`, иначе `A3A_fnc_initGarrisons` (стартовые гарнизоны, стороны, имена).
- **[F]** `init/fn_initServer.sqf:324-326` запускает три главных цикла:
  - `A3A_fnc_distance` — spawn/despawn маркеров;
  - `A3A_fnc_resourcecheck` — цикл раз в 10 минут;
  - `A3A_fnc_aggressionUpdateLoop` — цикл раз в минуту.
- **[F]** Там же запускаются `despawnQueueProcessor`, `garbageCleanerTracker` и циклы Rivals и случайных событий (`:327-333`).
- **[F]** Автосейв стартует после `savingServer = false` (`init/fn_initServer.sqf:335-338`).

## 2. AI commander: ресурсы, war level, выбор атаки

Отдельной функции «AI commander» нет. Его роль выполняют `aggressionUpdateLoop` и `chooseAttack`.

**`Base/fn_aggressionUpdateLoop.sqf`** (сервер, цикл раз в 60 с):
- **[F]** Если активных игроков нет, цикл спит (`:12-16`). Таймер ресурсов AI при пустом сервере не идёт.
- **[F]** Стеки агрессии `aggressionStackOccupants/Invaders` сдвигаются и очищаются (`:22-29`), затем вызывается `calculateAggression` (`:32`).
- **[F]** Баланс считается от числа игроков и `tierWar` (`:43-46`):
  - `A3A_balancePlayerScale = (игроки^0.8 + 1 + tierWar/4)/6 * enemyBalanceMul/10`;
  - `A3A_balanceVehicleCost = 100 + tierWar*10`.
- **[F]** Ресурсы делятся на два пула на каждую сторону: *Defence* и *Attack*.
  - Occupants: `:57-72`, при отсутствии аэродрома ×0.6 (`:61-62`).
  - Invaders: `:83-110` (не в gameMode 3). Без аэродрома у них падает только defence-приток, ×0.2 (`:90`).
  - Часть притока перераспределяется между пулами по заполненности defence (`:64-68`).
  - Defence ограничен сверху (`min _maxDef`, `:71`), attack не ограничен.
- **[F]** Если `A3A_resourcesAttackX > 0` и нет `bigAttackInProgress`, вызывается `chooseAttack`. При неудаче из пула вычитается `_resRateAtk*10`, чтобы не спамить (`:74-81`, `:102-109`).
- **[F]** `tierWar` считается в `OrgPlayers/fn_tierCheck.sqf:19-25` как `1 + floor(9*sqrt(rebelPoints/(0.7*totalPoints)))`, максимум 10. После этого делается `publicVariable`. Точка вызова — `markerChange` (`Base/fn_markerChange.sqf:35, 323`) и `cityChangeSide`.

**`Base/fn_chooseAttack.sqf`:**
- **[F]** Цели строит `findAttackTargets` (`Base/fn_findAttackTargets.sqf`):
  - кандидаты: `airportsX + outposts + seaports + factories + resourcesX + milbases`; города добавляются, только если целью является teamPlayer (`:24-25`);
  - `Synd_HQ` добавляется, если известность HQ `A3A_curHQInfoOcc/Inv >= 1` (`:29-30`);
  - вес = `(value / difficulty^0.8)^2`, где difficulty — локальная угроза плюс угроза пролёта (`:187`); города у Occupants идут по ярлыку снабженческого конвоя (`:135-141`).
- **[F]** В `chooseAttack:40-53` при `gameMode == 1` добавляются цели противоположной вражеской стороны. Веса целей-повстанцев масштабируются по `tierWar` и агрессии (`:48`).
- **[F]** Отсечение: берутся цели с весом выше `max/10` (`:76-81`). Цель выбирается через `selectRandomWeighted` (`:86`).
- **[F]** Ветвление по типу цели:
  - город: `invaderPunish` у Invaders при включённых наказаниях (`:104-111`), иначе снабженческий конвой `A3A_fnc_convoy` (`:112-116`);
  - `Synd_HQ`: `attackHQ`, сразу ставит `HQAttackInProgress` (`:122-128`);
  - настоящая атака, если `spawner != 2` или цель у повстанцев: `wavedAttack`, волн максимум 3 (`:132-146`);
  - симуляция, если цель не заспавнена и принадлежит ИИ: списываются ресурсы defence/attack, вызывается `markerChange`, гарнизон создаётся «бесплатно» через `garrisonUpdate` (`:148-185`).
- **[F]** Стоимость атак: −400 attack за волновую атаку, штурм HQ и наказание; −200 за конвой (`:109, 115, 124, 143`). Списание идёт через `Base/fn_addEnemyResources.sqf:26-39`, пулы `"attack"`, `"defence"` и `"legacy"` (пополам).

## 3. Владение секторами и смена сторон

- **[F]** Состояние владения хранится в `sidesX` как namespace `sidesX getVariable marker`. Запись везде идёт с `, true` (MP-синхронизация).
- **[F]** Способы смены стороны:
  1. **`Base/fn_zoneCheck.sqf`** (сервер, через `remoteExec ... 2`). Это захват по численности: если врагов больше `3×` защитников (`:64`) → `remoteExec markerChange` (`:68`). Вызывается из `enemyUnitKilledEH.sqf:107`, `wavedAttack:172`, `singleAttack:58`.
     - **[F]** Защита от флуда: мьютекс `zoneChecksMutex` с задержкой 0.25 с (`:27-40`).
     - **[F]** Авто-захват повстанцами заблокирован: победа teamPlayer через zoneCheck отклоняется (`:67`). Повстанцы захватывают сектор только действием флага (`flagaction`, не разбирался).
  2. **`Base/fn_markerChange.sqf`** — основная функция смены. Только на сервере (`:3`).
     - Защита: аэродромы и милбазы нельзя взять при `tierWar < 3` (`:9-10`); `markersChanging` как мьютекс (`:14-15`).
     - Записывает `sidesX` и обнуляет гарнизоны (`:48-56`).
     - Если победил teamPlayer, старый гарнизон сдаётся через `surrenderAction`, и считается контратака `singleAttack` (`:61-85`). Если победил ИИ, гарнизон заполняется из `garrison_preference`: одна случайная строка идёт в `_requested`, остальные сразу заполнены (`:86-113`).
     - Обновление маркера `mrkUpdate` и `updateReinfState` (`:117, 133`).
     - Изменения агрессии по типу точки (аэродромы +50/150 и т.п., `:137-308`) через `addAggression` (`:343-344, 382-383`).
     - Событие `CBA_EVENT_SERVER_MARKER_CHANGE` (`:402`). Если победил teamPlayer, вызывается `defeatFactionIfPossible` (`:404-406`).
  3. **`Base/fn_cityChangeSide.sqf`**: города меняются по поддержке населения. Это происходит в `init/fn_resourcecheck.sqf:107-137`: порог 1.5× и 0.667× соотношения повстанцы/правительство, плюс `townBattle` (skirmish), если выпал шанс.
- **[F]** Флип города: `sidesX`, `garrison` (пустой), `mrkUpdate`, `addAggression` (`cityChangeSide:12-16, 29-32`).

## 4. Garrison

- **[F]** Три слоя данных, все в namespace `garrison`:
  - старый плоский: `garrison getVariable marker` — список классов юнитов;
  - Wurzel-слой: `<marker>_garrison`, `<marker>_requested`, `<marker>_over`;
  - кулдауны: `_lootCD`, `_powCD`, `_samDestroyedCD`.
- **[F]** `CREATE/fn_garrisonUpdate.sqf`: единственная точка записи в плоский гарнизон; режимы −1 (убрать один), 1 (добавить), 2 (добавить массив) (`:5, 41-47`). Только на сервере.
  - Мьютекс — глобальный флаг `garrisonIsChanging`. Ожидание: `waitUntil {!garrisonIsChanging}`, затем установка (`:33-34`).
  - Вызывающие обращаются через `remoteExec [..., 2]`: `enemyUnitKilledEH:106`, `enemyUnitDeletedEH:51`, `reinforcementsAI:117,126`, `garrisonAdd:43`, `addToGarrison:125`, `Missions/fn_convoy:547`.
  - **[F]** Проверка стороны на `:35-37` предотвращает запись в маркер, сменивший владельца.
- **[F]** Реинфорсмент и пополнение: `reinforcementsAI` раз в 10 минут (`resourcecheck:226`).
  - Объём: `4 * round(0.1 * defenceResources / 40)` юнитов на сторону (`reinforcementsAI:50`).
  - Приоритет у маркеров с наибольшей долей недостающих войск (`:74, 78`). Маркеры с недавними боями (`getRecentDamage > 50`) и в `forcedSpawn` пропускаются (`:63, 69`).
  - Если рядом есть игроки (`distanceSPWN1`), отправляется реальный `patrolReinf`, иначе гарнизон дописывается напрямую (`:120-127`).
  - Killzones (`killZones`) очищаются с темпом по агрессии (`:11-26`).
- **[F]** Также из `reinforcementsAI:133-135`: `AAFroadPatrol` до `3 * balancePlayerScale` в час.

## 5. Spawn / despawn

**`Base/fn_distance.sqf`** — единственный планировщик спавна, сервер, бесконечный цикл по `markersX + milAdministrationsX` (`:434-486`).
- **[F]** Три состояния в `spawner getVariable marker` (`:30-32`): 0 = ENABLED (юниты есть, симуляция включена), 1 = DISABLED (симуляция выключена `enableSimulationGlobal false`, юниты остаются), 2 = DESPAWN (юниты удалены).
- **[F]** Для каждой стороны своя функция: `_processOccupantMarker` (`:38`), `_processFIAMarker` (`:156`), `_processInvaderMarker` (`:259`). Радиусы:
  - Occupants/Invaders реагируют на teamPlayer в `distanceSPWN` и на противников в `distanceSPWN2` (`:49-50, 269-270`);
  - FIA реагирует на Occupants/Invaders в `distanceSPWN` и на игроков в `distanceSPWN2` (`:167-169`).
  - Переход ENABLED → DISABLED → DESPAWN происходит при выходе из `distanceSPWN` и `distanceSPWN1` (`:88, 209-211`).
- **[F]** При переходе DESPAWN → ENABLED создаётся скрипт по типу маркера через `A3A_fnc_scheduler`: города (`createAICities`), контрольные точки (`createAIcontrols`), аэродромы (`createAIAirplane`), ресурсы/фабрики (`createAIresources`), аванпосты/порты (`createAIOutposts`), милбазы (`createAIMilbase`), админзоны (`createAIMilAdmin`; в блоке Invaders этого case нет, `:360-364`). Для FIA создаются `createSDKGarrisons` и `SCRT_fnc_outpost_create*` (`:234-254`).
- **[F]** Гражданские в городах: отдельный ключ `<marker>_civ`, порог по времени 30 с (`:369-408`).
- **[F]** Список «spawner»-юнитов обновляется раз в `COUNT_CYCLES+1` проходов (`:439-468`). Самолёты на скорости >80 км/ч и воздух >50 исключаются из учёта игроков (`:452, 466`).
- **[F]** Тайминг цикла: `_time = 1 / count(markers)` задержка на маркер, весь обход ≈ 1 секунда игрового времени (`:424, 471`).
- **[I]** В `case (_marker in controlsX)` в `_processOccupantMarker` стоит строка `[_marker,1] call A3A_fnc_addTimeForIdle;` прямо внутри `switch`-блока между case (`:122-123`). В SQF это выражение внутри `switch do { ... }` вычисляется как часть блока case-списка и не должно вести себя как «общий пролог». Это похоже на случайно оставшуюся строку, а не реально работающую логику. Проверить в игре не могу.

**Группы и техника:** `CREATE/fn_groupDespawner.sqf:20-27` и `CREATE/fn_VEHdespawner.sqf:17-20` удаляют только если рядом нет игроков и противников (`distanceUnits` с `distanceSPWN`).

## 6. Patrol / reinforcement / attack orchestration

| Механизм | Инициатор | Исполнитель |
|---|---|---|
| Реинфорсмент гарнизонов | `resourcecheck:226` → `reinforcementsAI` | `patrolReinf` (реальный) или `garrisonUpdate` (прямой) |
| Дорожные патрули AAF | `reinforcementsAI:133-135` | `AAFroadPatrol` |
| Волновая атака | `chooseAttack:145` | `wavedAttack` → `createAttackForceMixed/Air` |
| Симулированный захват | `chooseAttack:163` | `markerChange` + `garrisonUpdate` |
| Контратака после потери | `markerChange:80` | `singleAttack` |
| Наказание города | `chooseAttack:111` | `invaderPunish` |
| Конвой снабжения | `chooseAttack:116` | `A3A_fnc_convoy` |
| Штурм HQ | `chooseAttack:127` | `attackHQ` |

- **[F]** `wavedAttack` (`CREATE/fn_wavedAttack.sqf`):
  - добавляет цель в `forcedSpawn` (`:22`);
  - число машин зависит от `A3A_balancePlayerScale` (`:62`);
  - воздушная поддержка выбирается взвешенно из UAV/CAS/CASDIVE/ASF/AH (`:99-117`);
  - волна завершается захватом, потерей 75% войск или таймаутом 15 минут (`:144-169`);
  - по завершении: `VEHDespawner`, `enemyReturnToBase`, затем `bigAttackInProgress = false` (`:200-210`).
- **[F]** Глобальный флаг `bigAttackInProgress` сбрасывается в `wavedAttack:209`, `attackHQ:116`, `invaderPunish:161`, `townBattle:40,295`. Сброс происходит в конце функции, а не в `finally`.
- **[I]** Если одна из этих функций завершится досрочно из-за ошибки скрипта, `bigAttackInProgress` может остаться `true`, и новые атаки обеих сторон блокируются. Явного защитного таймаута я не нашёл.

## 7. MP-синхронизация

- **[F]** Все критичные переменные публикуются: `sidesX`, `garrison` и `spawner` через `setVariable [.., .., true]`; `tierWar`, `bigAttackInProgress`, `forcedSpawn`, `A3A_activePlayerCount`, `A3A_balancePlayerScale`, `difficultyCoef` — через `publicVariable`.
- **[F]** Серверные функции вызываются клиентами и HC через `remoteExec [..., 2]` (`garrisonUpdate`, `zoneCheck`, `markerChange`, `addAggression`, `citySupportChange`).
- **[F]** `A3A_resourcesAttack/DefenceOcc/Inv` в `publicVariable` не выставляются. Они серверные.
- **[F]** В `reinforcementsAI` стоит комментарий, что планировщик убран, так как он вызывает ошибки на HC (`resourcecheck:224-226`). Реинфорсмент поэтому идёт `spawn` на сервере.

## 8. Персистентность

- **[F]** Сохраняется (`Save/fn_saveLoop.sqf`): `garrison` (список + кулдауны, `:376-393`), `wurzelGarrison` (`:374, 384-389`), `aggressionOccupants/Invaders` (`:176-177`), `areOccupantsDefeated/areInvadersDefeated` (`:181-182`), `killZones` (`:567`), `destroyedSites` (`:168`), `bombRuns`, `minesX`.
- **[F]** Ресурсы: в `saveLoop:490-505` вычисляются «потраченные на активных юнитов» ресурсы, которые возвращаются в пул перед сохранением; на загрузке читаются в `loadStat:320-325` как `enemyResources` (4 числа: defence Occ, defence Inv, attack Occ, attack Inv).
- **[F]** При загрузке `aggressionLevel*` и стек восстанавливаются, затем вызывается `calculateAggression` (`loadStat:98-107`).
- **[F]** Не сохраняется: `spawner` (после загрузки состояние пересоздаётся циклом `distance`), `bigAttackInProgress` и `forcedSpawn` (сбрасываются).
- **[F]** `HQKnowledge` сохраняется как `A3A_curHQInfoOcc/Inv` (`loadStat:327-329`).

## 9. UI

- **[I]** Прямых обращений к `A3A_resourcesAttack*` в UI-слое (`gui`, `Dialogs`) grep не нашёл. Игрок видит агрессию через строки в `getAggroLevelString` и `statistics` (в обоих я эти файлы не читал). Подтвердить маппинг «внутренние пулы → число на экране» нельзя.
- **[F]** Уведомления о смене сторон идут через `BIS_fnc_showNotification` в `markerChange:178-305`.

## 10. Найденные расхождения

1. **[F] Мёртвый код:** `Garrison/fn_updateGarrison.sqf` не вызывается нигде в `A3A`. В нём `_garCount` используется в цикле на `:26` до присваивания на `:49`. Если бы вызвали, цикл упал бы с ошибкой неопределённой переменной. Это следствие того, что функция не используется.
2. **[I]** `chooseAttack.sqf:44`: `exitWith {}` внутри `if (gameMode == 1) then {...}` выходит только из этого блока, а не из функции. Результат: при отсутствии вражеских целей функция не прерывается, а идёт дальше с одними повстанческими целями. Поведение вероятно задумано, но комментария нет.
3. **[F]** `reinforcementsAI.sqf:37-41`: `_fnc_pickSquadType` принимает параметр `_count`, но проверяет `_numTroops` из внешней области (`:39`). Работает только потому, что вызывается внутри цикла, где `_numTroops` уже определён.
4. **[I]** `zoneCheck:51-55` содержит проверку `assert(count _keys == 2)` только в `__A3_DEBUG__`; в релизе отсутствие двух ключей приведёт к `nil` в `_enemy2` без диагностики.

## Что не проверено

`maxDefenceSpend`, `createAttackForceMixed`, `patrolReinf`, `calculateAggression`, `initGarrisons`, `garrisonSize`, UI статистики, HC-передача групп, `singleAttack`, `invaderPunish`, `attackHQ`, `townBattle` и модуль Rivals (SCRT) я не читал. Выводы о них — только по местам вызова.
You've hit your 5-hour limit · resets 5:50pm (Europe/Kyiv)

# Статус покрытия и продолжение

Этот файл — промежуточный результат задания Claude, а не завершённый полный аудит. Claude завершил обзор регистрации/запуска миссии и save/load, затем частичный обзор AI/захвата/garrison/spawn/атаки. В конце второго раздела перечислены функции и ветки, которые он не прочитал; результаты вызова/рассуждения об этих функциях не считать проверенными.

**Остановившее ограничение:** Claude Code вернул `You've hit your 5-hour limit · resets 5:50pm (Europe/Kyiv)` до разбора экономики, side missions, undercover, UI, content/extenders, сравнения с War Architect и проектирования целевой архитектуры.

**Закреплённая база:** `C:\Users\Admin\AppData\Local\Temp\AW_A3AU_v12.2.0`, официальный upstream `Antistasi-Ultimate-Community/A3-Antistasi-Ultimate`, тег `v12.2.0`, commit `71d6dcfc8204afc1f3e5faa96d6a355cab05a2b3`; локальный `git status` чистый. В корне upstream есть `LICENSE` с MIT License (copyright Antistasi Ultimate Team, 2023). Код не менялся.

**Не выполненные части:** economy/progression/trader/logistics; side mission lifecycle/city events/undercover/recon/fog-of-war; UI → server command → response/RPC; templates/maps/modsets/DLC/localization/extender boundary; сравнение с реальными исходниками War Architect; целевой blueprint и поэтапная миграция от BECTI; полноценная проверка лицензирования/third-party notices.

**Продолжить после сброса Claude quota:** прочитать перечисленные незавершённые разделы раздельными read-only вызовами; затем отдельно проследить `README.md`, `LAUNCHER_ARCHITECTURE_RU.md`, `docs/CLAUDE_PROJECT_HANDOFF_RU.md`, Control Center, BECTI builder/assets, addons и bridge в `C:\Users\Admin\Architect War`; завершить synthesis с доказательными ссылками `path:line`. Не редактировать игровой код и не утверждать live acceptance.
