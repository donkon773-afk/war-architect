# Шпаргалка интеграции шести новых модов (статический разбор, 2026-12-03)

Всё ниже прочитано по коду модов, **в игре не проверено**. Тексты скриптов (недоверенные данные, только читать):
`C:\Users\Admin\AppData\Local\Temp\claude\a7c80e3c147e52b2\057970d5-0067-4968-b1a8-14ef22ab3e19\scratchpad\newmods_src\`,
расшифрованные config.bin — там же в `..\derap\`. Папка временная: если её нет, тексты достаются заново из PBO Workshop
(`H:\SteamLibrary\steamapps\workshop\content\107410\<id>\addons`) через `arma_mcp.pbo`.

Моды: 3780303645 War Ships Package (HAFM), 3457658452 FPV Drones pack, 3045129955 FPV Drone Crocus (ArmaFPV 1.0.0),
3846425913 НРТК «Барсук», 3847024753 CV9030 MkIV, 3847642987 Silent Stealth.

## 1. HAFM: корабли и подлодки

**Автозапуск.** `createVehicle` + `createVehicleCrew` на сервере достаточно.
- Корабли: XEH InitPost → `HAFM_fnc_ShipInit` (только сервер, нужен CBA).
- Каждые 10 с `HAFM_fnc_Ship_AI_Check`: если игроков в экипаже нет — включает ИИ (`HAFM_fnc_Ship_AI_Move` раз в 5 с, радар, автооборона, CIWS).
- ИИ есть у: MEKO_TN/HN, FREMM, BUYAN, Admiral, Russen, ABurke, 052C, 052D. Нет у Replenishment(_OPF) и GunBoat. CB90 и RHIB — обычные лодки с башнями.

**Сигнатура:** `[_ship, [торпеда, кол-во], ПКР, ПЛУР, [крылатая, кол-во], CIWS[], [[точки], класс лодки], _AI]`.

**Что ИИ делает сам:** ищет только вражеские объекты типа `"Ship"` в 3000 м; ближе 1400 м — торпеда, дальше — ПКР, затем отход.
Ничего не делает при режиме огня группы BLUE/GREEN/WHITE. По земле и воздуху скриптовый ИИ не работает — только штатные башни
(пушки, ЗРК, CIWS), эффективность не подтверждена.

**Боезапас** (публичные переменные корабля): `"AI Torpedo"` = 6, `"AI Harpoon"` = 8, `"AI Decoy"` = 6,
`"Silo Status"` = [остаток, тип, максимум] для крылатых.

**Ручные пуски с сервера:**
- `[_ship,"LEFT"|"RIGHT"] call HAFM_fnc_Ship_AI_Harpoon` и `HAFM_fnc_Ship_AI_Torpedo` — боезапас сами не списывают.
- Удар крылатой ракетой по координатам (сам ИИ так не стреляет):
```sqf
_ship setVariable ["Cruise Waypoints", [[_pos, true]], true];
_ship animateDoor ["hatch1L", 1];   // ждать doorPhase "hatch1L" == 1, скорость корабля <= 5
["HAFM_CruiseFire", [_ship]] call CBA_fnc_serverEvent;
```
- Люк `hatch1L` есть у FREMM, BUYAN, Admiral, ABurke, 052C, 052D, Virginia, Yasen. У 052C крылатых ракет 0. У MEKO и Russen крылатых нет.

**ПРО корабля:** цель — любой `MissileCore` в 3200 м **без проверки стороны**, сбитие через `deleteVehicle`. Свои ракеты тоже сбиваются.

**Вертолёт на палубе** для ИИ: `_heli attachTo [_ship,[0,0,z],"helipoint"]` + `_ship setVariable ["Ship Helicopter", _heli, true]`.

**Подлодки:** `HAFM_fnc_init [_sub, торпеда, ПКР, [крылатая, кол-во]]`, ИИ включён всегда. Боезапас `"AI Torpedo"` 10, `"AI Harpoon"` 4.
Глубина: `_sub animate ["senkou", метры]` + переменные `"Current Depth"`, `"Diving"`. Точки маршрута `wpSubPeriscopeDepth`,
`wpSubSurface`, `wpSub20Depth`, `wpSub35Depth`. На мелководье `check_Sub_Aground` наносит урон.

**Ловушки:**
- ГСН ПКР и торпед не проверяют сторону — могут попасть по своим кораблям рядом.
- Логика на сервере, `doMove` требует локального юнита → **экипажи кораблей держать на сервере** (`SX_fnc_noHC`).
- `HAFM_fnc_SubmarinePBOInit` ставит `inGameUISetEventHandler ["Action", …]` и затирает чужой такой же обработчик.
- Дубль PBO: `HAFM_Navy_Core`/`hafm_naval_weapons`/`hafm_navy_men` побайтно те же, что в моде 1523363834 — в пресете оставить один.

**Классы.** WEST: `HAFM_ABurke`, `HAFM_FREMM`, `HAFM_MEKO_TN`, `HAFM_MEKO_HN`, `HAFM_Russen`, `HAFM_Replenishment`, `HAFM_CB90_BLU`,
`HAFM_GunBoat_BLU`, `HAFM_RHIB`, подлодки `HAFM_214`, `HAFM_209`, `HAFM_Virginia`. EAST: `HAFM_Admiral`, `HAFM_BUYAN`, `HAFM_052C`,
`HAFM_052D`, `HAFM_Replenishment_OPF`, `HAFM_Yasen`. IND: `HAFM_CB90`, `HAFM_GunBoat`, `HAFM_Russen_IND`. Экипажи: `HAFM_NAVYMAN_BLU`,
`HAFM_NAVYMAN_CSAT`, `HAFM_NAVYMAN_AAF` (сверяйте по индексу классов перед использованием).

## 2. ArmaFPV Crocus (новая 1.0.0, мод 3045129955)

Модель сигнала считается **только на клиенте пилота-игрока**: дальность `FPV_MaxFlightDistance` (4000), ретранслятор `FPV_Retranslator`
+2500, минус 5% за препятствие (до 8), рельеф; глушилки `Sania`/`Sania_with_tripod` в 1000 м с `DB_jammer_isActive` обнуляют сигнал
за ~0,6 с; связь рвётся при сигнале ≤ 0,05 в зоне глушилки 5 с → `DB_fnc_fpv_onSignalLost [_player,_uav]`. У Crocus под ИИ модели сигнала нет.

**Точки для нашей РЭБ:** публичного «задать сигнал» нет. Варианты: активный объект класса `Sania` рядом; `DB_fnc_fpv_onSignalLost`
на клиенте пилота; подмена `DB_fpv_signalLossThreshold` / `DB_fpv_signalLossDuration`.

**Подрыв:** `[_uav] call DB_fnc_fpv_onDestroy` или `_uav setDamage 1`. БЧ `FPV_RPG42_AT`, для `_AP` — `R_TBG32V_F`.

**ИИ без оператора:** `[_drone,_target] spawn DDT_fnc_GuideToTarget` (DrongosDroneTweaks), `FPV_AI_Drones_fnc_fpvLogic`, рюкзак + DDT.
Ловушка: настройка `FPV_isUavCaptive` (вкл. по умолчанию) делает дрон «пленным» — fpvLogic может не видеть врагов (не проверено).

**Классы:** `B_/O_/I_Crocus_AT`, `_AP`, варианты `_TI`; ретранслятор `FPV_Retranslator`.

**Старая версия в паке (3457658452 `armafpv.pbo`) против новой:** тот же префикс `ArmaFPV` и CfgPatches `ArmaFPV_Data`. Старая:
6 классов, `fpv_handleConnect` с `postInit=1` без проверки интерфейса (вечные циклы на сервере и HC), обрыв по любому слабому сигналу,
дальность 1500. Побеждать должна новая: в пресете порядок «пак → Crocus». Запасной путь — локальная копия пака без `ArmaFPV.pbo`
(Workshop не править).

**Проверка в рантайме:** новая — `isClass (configFile >> "CfgVehicles" >> "O_Crocus_AT_TI")`, `!isNil "DB_fnc_fpv_ppfx_start"`;
старая — `isClass (configFile >> "Extended_PreInit_EventHandlers" >> "my_preInit")`.

## 3. fpv_ai_drones

Вызов только через spawn там, где дрон локален; 14 параметров без значений по умолчанию:
```sqf
[_uav, ["LandVehicle","Car","Tank"], "vehicles", 7, 3, 5, true, "SatchelCharge_Remote_Ammo", 200, 0.5, 10, 0.1, 5, 50] spawn FPV_AI_Drones_fnc_fpvLogic
```
Модуль `FPV_AI_Drones_fnc_initModule` — вечный цикл по всем дронам класса, `isGlobal=1` (дублируется на каждой машине): не использовать.
Нагрузка: цикл со `sleep 0.05` и постоянным `doMove`, поиск по `vehicles`/`allUnits` раз в секунду на дрон; объявляет глобальные функции
с общими именами (`isStuck`, `is_dead`…). Остановка: `terminate` своего handle + сброс переменной дрона `"initialized"`.
С новой ArmaFPV подрыв двойной (свой заряд + обработчик killed).

## 4. Sania / Volnorez (глушилки)

Сервер, раз в 0,5 с: все `allUnitsUAV` с работающим двигателем в радиусе `DB_Jammer_maxJamDistance` (600) — **без проверки стороны**.
Дрон под ИИ: мгновенно убиваются водитель и стрелок. Дрон под игроком: `DB_fnc_jammerUavDisable` на его клиенте. Crocus с игроком:
флаг `DB_jammer_isUavJamming`, дальше модель сигнала.
- Переменные: `DB_jammer_isActive` (объект), `DB_jammer_isUavJamming`, `DB_jammer_customUavBehavior` (дрон).
- Поставить: `createVehicle ["Sania_with_tripod", _pos, [], 0, "NONE"]` на сервере — активна сразу. Выключить:
  `_j setVariable ["DB_jammer_isActive", false, true]`. Мобильная — `attachTo` к технике. `Volnorez_1` наследует `Sania`.
- Исключить свой дрон из глушения: `_uav setVariable ["DB_jammer_isUavJamming", true, true]` (скрипт считает его уже заглушённым и не трогает экипаж — проверьте по `fn_jammerInit.sqf`).

## 5. Lancet, Switchblade, Zala, Shark, Orlan, Mavic

- **Lancet / Изделие-53** (`lancet_tripod_launcher_o/b/i`, `izdelie_*`): только игрок (Fired удаляет снаряд и ведёт камеру у игрока). Для ИИ вызова нет.
- **Switchblade** (`B_/I_SwitchBlade_300/600`, варианта `O_` нет): логика клиентская, на выделенном сервере циклы не стартуют. От ИИ — не подтверждено.
- **Zala, Shark, Orlan** (`zala421_uav_*`, `shark_uav_*`, `orlan_F_*`): разведчики без оружия, годятся для обычных точек маршрута ИИ.
- **orlan_fire_support:** для ИИ нижний уровень:
  `[_startPosASL, "OrlanFS_Ammo", _targetObject, 180, false, [0,0,0.25], 5.0, true] spawn orlan_fs_fnc_guideProjectile` (цель — объект).
- **Mavic** (`Mavic_3_OPF/BLU/IND/CIV`, `Mavic_3T_*`): `[_uav, "Mavic_VOG25"] call mavic_drop_fnc_initDrone` (до двух гранат), сброс
  `[_uav, true] call mavic_drop_fnc_dropGrenade`. Ловушка: `mavic_fnc_init` на выделенном сервере виснет на `waitUntil {!isNull player…}`.

## 6. Булат и CDE

- **Булат** (`NER_item_bulatv3`): работает и у ИИ там, где юнит локален. Раз в 0,5 с: `allUnitsUAV` в 1000 м, двигатель включён, прямая
  видимость, любая сторона → звук и `_unit reveal [_x, 4]`. `_unit call NER_bulatV3_performScan` → массив дронов.
  Выключить юниту: `_unit setVariable ["NER_bulatV3_enabled", false, true]`.
- **CDE** (подвес боеприпасов на дрон): только действия игрока. После подвеса любое попадание отцепляет и подрывает **все** attachTo-объекты
  дрона. Для ИИ применимо только `_drone call NER_CDE_dropAllAttachedCargo`.

## 7. НРТК «Барсук»

`O_Barsuk_UGV_F` (OPFOR, пулемёт 12,7 мм, экипаж `O_UAV_AI`), рюкзак `O_Barsuk_UGV_Bag_F`. `Barsuk_fnc_init` на всех машинах: батарея,
антенны и цикл, постоянно делающий `setAutonomous false` (будет ли ИИ сам стрелять — не подтверждено). Батарея: топливо тратится в движении,
1800 с; зарядки нет — `_v setFuel 1`. БК — проще `_v setVehicleAmmo 1`. Через 60 с после гибели заменяется остовом `Land_Barsuk_Wreck_F`.

## 8. CV9030 и Silent Stealth

- **CV9030** (`BCS_CV9030_F`, BLUFOR, 30 мм, ПТУР, 6 мест) — обычная БМП для ИИ. КАЗ `BCS_fnc_apsInit` стартует сама на сервере (EachFrame):
  перехватывает `MissileBase` и `RocketBase` в 80 м, **без проверки стороны**; 4 перехватчика. Управление:
  `_veh setVariable ["BCS_APS_enabled", false, true]`, `[_veh] call BCS_fnc_apsRearm`, остаток `BCS_APS_ammo`.
- **Silent Stealth:** только клиент; игроку `audibleCoef` 0 на корточках/лёжа/шагом, иначе 1 — перезаписывает значение миссии.

## 9. DrongosDroneTweaks (DDT) — в составе пака

`Start.sqf` на всех машинах, серверные циклы стартуют сами.
- **Register** (10 с): всем летящим малым дронам ставит малозаметность и отключает часть ИИ. Обход: заранее `_uav setVariable ["ddtReg", true, true]`.
- **Циклы запуска** (30 с): пехота ИИ любой стороны с рюкзаком/магазином дрона сама запускает его по известным целям (Crocus — камикадзе,
  бомбер — сброс `G_40mm_HE`, разведчик). Это двойное управление с War Kit.
- Исключить группу: `_grp setVariable ["ddtExclude", true, true]`. Полное отключение: `missionNamespace setVariable ["ddtExit", true]` до postInit.
- **Отладка включена по умолчанию** (`ddtDebug`) — спам в чат всем.
- Подменяет глобальную `lxRF_fnc_RC40_recon`.

## 10. Что запускается на выделенном сервере и HC (нагрузка «даром»)

- HAFM: `HAFM_fnc_PBOInit`, `HAFM_fnc_SubmarinePBOInit` (preInit); `AK603_fnc_handleConnect` (postInit, вечный цикл 0,1 с без проверки интерфейса).
- ArmaFPV из пака: `DB_fnc_fpv_handleConnect` (postInit, вечные циклы) — ещё одна причина, чтобы победила новая версия.
- sania: `XEH_clientInit` (вечное ожидание экрана), `DB_fnc_jammerInit` (сервер).
- DDT: `Start.sqf` (на сервере три цикла). mavik: `Mavic_fnc_handleConnect` (postInit, два вечных цикла без проверки интерфейса).
- ner_bulat_v3: EachFrame на каждой машине. Barsuk: три цикла на каждый дрон на каждой машине. CV9030: EachFrame на сервере, пока есть машины.

## 11. Не проверено

Всё поведение в игре; порядок победы двух ArmaFPV; эффект `setCaptive` и `setAutonomous false` на ИИ; эффективность башен HAFM по воздуху
и земле; SQF Orlan/Zala/Shark; `@ArmaFPV_Compat` и `@SDB_InteropTweaks`.
