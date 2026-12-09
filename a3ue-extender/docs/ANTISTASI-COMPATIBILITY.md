# Совместимость с Antistasi Ultimate: интеграционная заметка

## Статус доказательств

- Исходные наблюдения ниже основаны на чекауте Antistasi Ultimate v12.0.3 (`AW_A3AU_v12.0.3`). Пути указаны относительно его корня.
- Отдельный отчёт [`INSTALLED-WORKSHOP-FINGERPRINT-2026-10-28.md`](INSTALLED-WORKSHOP-FINGERPRINT-2026-10-28.md) фиксирует хеши всех 14 PBO Workshop-элемента **3020755032** и полное сравнение доступных payload-исходников с этим чекаутом: 3 335/3 336 сравнимых путей совпали; различия ограничены packaging include и source-only PSD. Это подтверждает соответствие сравниваемых файлов, но не подпись Workshop, выбор активного modline, загрузку конфигурации или поведение в движке.
- Эта заметка по-прежнему не является доказательством живой совместимости: runtime-инициализация, локальность и поведение кампании требуют отдельного прогона Arma.

## 1. mapInfo и NavGrid

### Регистрация (config.cpp)

- `A3A/addons/maps/config.cpp:17-20`: `class A3A` включает `mapInfo.hpp` и `NavGrid.hpp`.
- `A3A/addons/maps/mapInfo.hpp:1-69`: каждая карта подключается через `#include "Antistasi_<Map>.<Map>\mapInfo.hpp"`.
- `A3A/addons/maps/NavGrid.hpp:2-69`: `class NavGrid` содержит запись `<worldName> = QPATHTOFOLDER(...\navGrid.sqf)`.
- Пример класса карты: `A3A/addons/maps/Antistasi_Altis.Altis/mapInfo.hpp:2` (`class altis`), поля вроде `population`, `garrison`, `climate` (строки 3, 14, 23).

### Поиск mapInfo (приоритет миссии над аддоном)

- `A3A/addons/core/functions/init/fn_getMapInfo.sqf:1-4`: сначала `missionConfigFile/"A3A"/"mapInfo"/toLower worldName`, при отсутствии класса `configFile/...`.
- Тот же шаблон (с проверкой `isClass`):
  - `.../init/fn_initBases.sqf:65-66`
  - `.../Builder/fn_initBuildableObjects.sqf:18, 44`
- `.../init/fn_initVarCommon.sqf:93-96` читает `climate` по `isText` в миссии, иначе из `configFile`.
- Ключ mapInfo приводится к нижнему регистру (`toLower worldName`).

### Поиск и загрузка NavGrid

- `A3A/addons/core/functions/Pathfinding/fn_loadNavGrid.sqf:31-35`: путь берётся из `missionConfigFile/"A3A"/"Navgrid"/worldName` (если `isText`), иначе из `configFile/"A3A"/"Navgrid"/worldName`.
- Ключ NavGrid используется **без** `toLower`. В `NavGrid.hpp` регистр имён неоднороден (например `Chernarus_Winter`, строка 8). Класс конфига в Arma нечувствителен к регистру. Это не проверялось в игре.
- Далее по тому же файлу:
  - `:37` проверка `fileExists`;
  - `:38-47` `preprocessFileLineNumbers`, срез присваивания и `parseSimpleArray` в глобальную `NavGrid`;
  - `:48-51` пустой результат даёт ошибку;
  - `:53-71` заполнение `A3A_navCellHM`;
  - `:73` флаг `roadDataDone = true`.
- Повторная загрузка отклоняется при заданном `roadDataDone` (`:24-27`).
- Точки вызова:
  - сервер: `A3A/addons/core/functions/init/fn_initServer.sqf:58-59` (`loadNavGrid`, затем `addNodesNearMarkers`);
  - headless client: `.../init/fn_initClient.sqf:51-58`. `addNodesNearMarkers` ждёт `serverInitDone`.
- Формат узла по использованию: `NavGrid#i#0` позиция, `#1` остров, `#3` связи (`.../Pathfinding/fn_findNavDistance.sqf:19-43`).
- `addNodesNearMarkers` **дописывает** узлы в `NavGrid` (`.../Pathfinding/fn_addNodesNearMarkers.sqf:84-99`), так что индексы не стабильны между сессиями и добавленные узлы в файле отсутствуют.

**Вывод для расширения:** читать `A3A_fnc_getMapInfo` и ждать `roadDataDone` (и `serverInitDone` для маркерных узлов). Не подменять `NavGrid` и не перезагружать его.

## 2. Событие AIVehInit

### Регистрация и сигнатура

- `A3A/addons/events/Events.hpp:2-21`:
  - параметр `_0`: `OBJECT`, обязателен (строки 10-14);
  - параметр `_1`: `SIDE`, обязателен (строки 15-19);
  - `isLocal = 1` (строка 7): флаг, по комментарию означающий «только на локальной машине».
- Поиск по `A3A/addons/events` показал, что `isLocal` читает только `Events.hpp`. `triggerEvent` его не проверяет, поэтому флаг похож на документацию, а не на механизм.

### Подписка и вызов

- `.../events/functions/fn_addEventListener.sqf:28-53`:
  - параметры `[event, id, callback]`, где callback это `String` (имя функции) или `Code`;
  - реестр это хеш-таблица по событию и id;
  - тот же id перезаписывает прежний обработчик (`:51`);
  - возвращает `[event, id]`.
- `.../events/functions/fn_triggerEvent.sqf:23-46`:
  - событие должно быть классом в `configFile >> "A3A" >> "Events"` (`:30`), иначе предупреждение и выход;
  - обработчики вызываются синхронно через `call` с массивом аргументов (`:37-44`);
  - для строкового callback функция ищется в `missionNamespace`, затем в `uiNamespace` (`:41`);
  - обработчики стоят в отдельных ветках без защиты от ошибок. Исключение в одном обработчике может сорвать оставшуюся цепочку (в SQF `call` не перехватывает ошибки).
- Проверка типов `fn_validateEventArguments.sqf:24-64` включена только под `#ifdef VALIDATE_EVENT_ARGUMENTS` (`fn_triggerEvent.sqf:32-34`). Определения этого макроса в проверенных `*.hpp` под `A3A/addons` не найдено, поэтому считать проверку выключенной нельзя утверждать окончательно (макрос может быть задан в другом месте).

### Жизненный цикл

- Единственный вызов события: `A3A/addons/core/functions/CREATE/fn_AIVEHinit.sqf:292-294`, **в самом конце** функции, при `!isNull _veh`: `["AIVehInit", [_veh, _side]] call EFUNC(Events,triggerEvent)`.
- Сигнатура самой функции: `params ["_veh", "_side", "_resPool", ["_excludeTrails", false]]` (`:14`).
- События **не будет**, если функция вышла раньше:
  - `isNil "_veh"` (`:16`);
  - техника без экипажных мест (`:19-22`);
  - техника уже инициализирована (`ownerSide` задан): происходит только смена стороны через `vehKilledOrCaptured` (`:29-32`). Повторная передача трофейной или перепроданной техники событие не вызывает.
- До события уже выполнены: `ownerSide`, `originalSide`, `A3A_resPool` (`:34-38`), обработчики урона, `GetIn`, `Killed`, `Deleted` (`:63-278`), запуск `cleanserVeh` (`:285`).
- `A3A_resPool` по умолчанию `"legacy"` (`:37`).

### Локальность и место вызова

- Неизвестно, где именно будет выполнен обработчик: он исполняется там же, где вызвана `AIVEHinit`. По исходникам вызовы идут из серверных и HC-функций, например `fn_createAttackVehicle.sqf:37` (в заголовке: «Execution on: HC or Server», `:3`) и `fn_createAttackVehicle.sqf:27-37` для серверной стороны. Для клиентов с интерфейсом вызовы `AIVEHinit` не найдены в проверенных вызовах CREATE.
- Вывод: не предполагать, что обработчик работает на сервере. Проверять `isServer`/`local _veh` внутри обработчика. Комментарий в `fn_AIVEHinit.sqf:217-222` описывает, что `HandleDamage` и `Killed` срабатывают только там, где техника локальна.
- Вызов `A3A_fnc_AIVEHinit` для техники повстанцев встречается в `.../REINF/fn_addFIAveh.sqf:54` и `.../REINF/fn_addBlackMarketVeh.sqf:41`, для поддержки в `.../Supports/fn_SUP_artillery.sqf:48`, `fn_SUP_howitzer.sqf:49`, `fn_SUP_mortar.sqf:66`, `fn_SUP_CASRoutine.sqf:31`, `fn_SUP_ASFRoutine.sqf:31`. Сторона может быть `teamPlayer`, `Occupants`, `Invaders` или `civilian`.

## 3. Безопасные границы расширения (на основе событий)

Допустимо:

- подписка через `A3A_Events_fnc_addEventListener` с уникальным id (например префикс расширения) и обработчиком `Code`;
- в обработчике только быстрые действия: проверить `_veh`, `_side`, прочитать переменные `ownerSide`, `originalSide`, `A3A_resPool`, записать **собственные** переменные с префиксом;
- тяжёлую работу выносить в `spawn`, но помнить, что к моменту выполнения техника может быть удалена (`isNull _veh`);
- перед чтением карты ждать `roadDataDone`, данные карты брать через `A3A_fnc_getMapInfo`.

Нежелательно:

- править `fn_AIVEHinit.sqf` и другие файлы Antistasi или переопределять `A3A_fnc_*`;
- менять `ownerSide`, `originalSide`, `A3A_resPool` напрямую: от них зависят возврат ресурсов и захват (`fn_vehicleDeletedEH.sqf:12-35`, `fn_AIVEHinit.sqf:228-239`);
- снимать чужие обработчики (`removeAllEventHandlers`) и `removeAllEventListeners` для общих событий (`.../events/functions/fn_removeAllEventListeners.sqf`);
- предполагать, что событие приходит для каждой техники (см. ранние выходы выше).

## 4. Известные риски: функции атаки и despawn

### Атаки

- `fn_createAttackVehicle.sqf:27-37`: порядок такой: `spawnVehicleAtMarker`, создание экипажа, `NATOinit` для экипажа, затем `AIVEHinit`. На момент события экипаж уже есть, а поведение атаки (`createVehicleQRFBehaviour`, `:88`) ещё не назначено.
- `fn_createVehicleQRFBehaviour.sqf:23-26` перезаписывает радар и удалённые цели (`setVehicleRadar 0` и др.), то есть может отменить установки расширения, сделанные в обработчике.
- Заголовок функции: «Execution on: HC or Server» (`:3`), `Scope: Internal` (`fn_createAttackVehicle.sqf:5`). Внутренние сигнатуры (`params` в `:24`, `fn_createVehicleQRFBehaviour.sqf:21`) не публичный API и могут отличаться в установленной сборке.
- Смена группы, ожидание порядка или назначение маршрута в обработчике `AIVehInit` рискуют конфликтовать с этим поведением.
- Вызов `AIVEHinit` из `createAttackVehicleOrbital` (`:37`) и функций гарнизонов (`fn_createAIOutposts.sqf`, `fn_createAIMilbase.sqf` и др.) дают разные контексты: не полагаться на один тип.

### Despawn и удаление

- `fn_VEHdespawner.sqf:4-24`: для не-повстанческой техники раз в 60 с удаляет её через `deleteVehicle`, если нет живого экипажа, нет прикрепления и рядом нет игроков (при `_checkNonRebel` также учитываются другие стороны). Ставит `inDespawner` и `A3A_despawnerHandle`.
- `fn_enemyReturnToBase.sqf:42-46`: группа в технике отправляется на базу, `groupDespawner` и `vehDespawner` запускаются через `spawn`.
- `fn_cleanserVeh.sqf:5-16` удаляет технику, уничтоженную при спавне, через 5 с. Она запущена до события (`fn_AIVEHinit.sqf:285`), поэтому в обработчике и в отложенных задачах нужна проверка `alive`/`isNull`.
- Обработчик `Deleted` (`fn_AIVEHinit.sqf:276-278`, `fn_vehicleDeletedEH.sqf:14-35`): при удалении исправной техники врага возвращает до 2/3 стоимости (пул не `legacy`) или списывает часть стоимости (`legacy`). Удаление техники расширением вручную изменит экономику противника.
- Удаление техники своим кодом (`deleteVehicle`) тоже запустит этот возврат.

## 5. Условия совместимости (gates)

После подтверждённого сравнения файлов остаются следующие проверки на **установленной и запущенной** сборке:

1. **Активный modline и конфигурация.** Подтвердить, что Arma действительно запускается с установленным Workshop item `3020755032`, а нужные `CfgFunctions` и event classes присутствуют в `configFile` на сервере и HC.
2. **Наличие событий.** В установленном `configFile` есть класс `A3A >> Events >> AIVehInit` с двумя параметрами (`OBJECT`, `SIDE`) и функции `A3A_Events_fnc_addEventListener`/`triggerEvent`.
3. **Вызов события.** В установленной `A3A_fnc_AIVEHinit` присутствует вызов `triggerEvent` в конце (`fn_AIVEHinit.sqf:292-294`) и не изменён порядок относительно `cleanserVeh`.
4. **Карта.** Для используемой карты есть класс `A3A >> mapInfo >> <worldname>` и запись `A3A >> Navgrid >> <worldName>` с существующим файлом.
5. **NavGrid.** `NavGrid` не пуст и `roadDataDone` выставлен до чтения данных расширением.
6. **Локальность.** Подтвердить, на какой машине (сервер, HC, клиент) срабатывает обработчик в выделенном и в листен-сервере. Эту проверку нельзя заменить чтением исходников.
7. **Функции атаки и despawn.** Не опираться на сигнатуры `createAttackVehicle`, `createVehicleQRFBehaviour`, `vehDespawner` без сверки с установленной версией.
8. **Живой тест.** Принять совместимость только после запуска игры с этой сборкой. Эта заметка такого теста не заменяет.

## 6. Что не проверялось

- Активная загрузка установленной копии Workshop-элемента 3020755032 в сервере, HC и клиенте.
- Определение макроса `VALIDATE_EVENT_ARGUMENTS` вне `*.hpp` в `A3A/addons`.
- Поведение на выделенном сервере, headless client и на живой карте.
- Взаимодействие с другими модами (CBA, LAMBS, VCOM и т. п.).
