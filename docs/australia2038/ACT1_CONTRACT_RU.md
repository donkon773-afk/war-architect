# Australia 2038 V2 — Акт I: контракт реализации, ред. 2 (04.11.2026)

Единственный источник правды для всех исполнителей. Редакция 2 учитывает 90 замечаний независимой проверки
(движок, баланс с прогоном в SQF-VM, полнота, стыковка). Имена используются буквально. Если контракт
противоречит коду, исполнитель делает минимальное решение, не ломает соседние модули и пишет об этом в отчёте.

Миссия: `C:\Users\Admin\Architect War\missions\Australia2038.australia` (не git; копия до правок —
`backups/a38-20261104-prestory`). Тесты: `tests/australia2038*.test.js`. Мост MACS: `C:\Users\Admin\Desktop\ИИ\JevLuna_Commander`.

## 1. Запрос пользователя

1. **Связь с командованием** не должна быть бесполезной: разведданные, местонахождение войск, примерные
   координаты наблюдаемой вражеской авиации дают небольшое количество очков, **если подтверждена достоверность**.
2. **Запросы поддержки**: наземный отряд, тяжёлая техника, удар артиллерии или РСЗО, штурмовая авиация или
   перехватчик в сектор. Доступность зависит **от общих возможностей западной коалиции**.
3. **Фаза 1 делится на несколько этапов.**
4. **Ветка ССО ВСУ**: игрок — сержант ГУР МО; договор о военном сотрудничестве, учения, обстрел города на южном
   побережье, наступление 4 ноября в 04:25, отход к западу. Украина официально не союзник. Глушилки, ГУР решает
   действовать само: расследование обстрела, поиск и вывоз граждан Украины, разведка. Первыми не стрелять. Штаб
   просит вывезти важного свидетеля из фронтового города на севере, город под обстрелом и штурмуется ОРА при
   поддержке авиации ОСПД. Во время эвакуации трёх граждан Украины группа втянута в городские бои и становится
   участником конфликта. Затем: поддержка сил быстрого реагирования, оборона приграничных точек, тыл врага и
   диверсии, разведка в центре, перехват диверсантов, поиск репортёра с видео о военных преступлениях ОРА и ОСПД,
   прикрытие гуманитарных коридоров. После определённого количества операций фаза кончается.
   **Фаза 2**: прибывает лишь небольшая часть НАТО; в Европе разногласия и страх нападения РФ, боеспособные силы
   не отправляют.
5. **Названия**: НАТО, ОСПД (Оборонительный Союз Пекинского Договора, красные), ОРА (Ополчение Республики Австралия, зелёные).
6. Сюжет детальнее и реалистичнее. **Текст и реплики натуральные.**

## 2. Канон

| Дата | Событие |
|---|---|
| начало 2038 | Переворот раскалывает страну. Федеральное правительство уходит в Перт. Восток провозглашает Республику Австралия, её вооружённые силы — ОРА. ОСПД признаёт Республику и держит у неё советников. |
| 2038 | Договор Украины с федеральным правительством о военном сотрудничестве. Не союз, не обязательство воевать. |
| 1 ноября | Отделение ГУР МО и ещё 60 инструкторов-ветеранов войны 2022–2026 прибывают на совместные учения под Пертом. |
| 3 ноября | Порт-Линкольн обстрелян. Кто стрелял, неизвестно. Федеральное правительство обвиняет ОРА и ОСПД, те — правительство и участников учений. |
| 4 ноября, 04:25 | ОСПД и ОРА наступают на всех направлениях. |
| 4–7 ноября | Север и юг потеряны, участники учений с тяжёлыми потерями отходят на запад. Глушилки режут внешнюю связь. |
| 8 ноября, 06:00 | **Старт кампании** (`[2038, 11, 8, 6, 0]`). Киев не отвечает, ГУР МО решает действовать само. |

«Октябрьский удар», «в октябре», «октябрьские бои», «обстрелы» во множественном числе убрать: один обстрел 3 ноября.
Виновник в этой части сюжета **не называется**: цепочка `S4_INQUIRY_*` не идёт в фазе I. «Чёрный журнал» (фаза II)
расследует именно этот обстрел.

## 3. Термины для игрока и LLM

Применяется ко всему тексту: брифинг, планшет, события, рация, контекст MACS, концовки, описание сценария.

| Было | Стало |
|---|---|
| Западная коалиция, коалиция (как сторона), Запад (как сторона), федеральные силы (как сторона) | НАТО |
| Восточная коалиция, Восток, Восточный блок | ОСПД |
| сепаратисты | ОРА |
| `_sideNames` в `fn_handleEvents.sqf` | `["НАТО","ОСПД","ОРА"]` |
| `SEP` / `SEPMIL` (`data/factions.sqf`, `fn_rpContext.sqf`) | «Вооружённые силы ОРА» / «Ополченцы ОРА» |
| UA в `fn_rpContext` | «ГУР МО и инструкторы ВСУ, союзом с НАТО не связаны» |
| DE в `fn_rpContext` | «Бундесвер, НАТО» |
| AUS | «Силы обороны Австралии» |
| штаб | «Штаб сил НАТО в Перте», позывной «Перт» |
| `A38_SEP_VICTORY` | title «Победа ОРА», subtitle «При поддержке ОСПД», description «НАТО потеряло последние районы на континенте.» |

Первое упоминание в брифинге расшифровывает ОСПД и ОРА. Географические «запад», «западное побережье» остаются.
Идентификаторы в коде (`SIDE_W`, `WCOM`, `A38-COALITION-`) не меняются. Маркеры карты правки не требуют.

## 4. Правила кода

- **Контекст исполнения.** Входные точки с клиента (`supportReport`, `supportRequest`, `supportLook`) начинаются строго так:
  `if (isMultiplayer && {isRemoteExecuted} && {remoteExecutedOwner != owner _unit}) exitWith {};` (образец `fn_sofInteract.sqf`).
  Шаблон из `fn_opAction` / `fn_sofRadioAction` запрещён: путь MACS идёт с сервера вне remote-exec и будет отвергнут.
- Входные точки только проверяют игрока и кулдаун и кладут строку в `A38_SUPPORT_QUEUE`. Связь входные точки не проверяют:
  `supportLink` защищён `{isRemoteExecuted}`, а они вызываются через remote-exec. Её проверяет `A38_fnc_supportTick` на ближайшем
  проходе (до 5 с): нет связи — штаб отвечает строкой `LINK`, кулдаун сбрасывается. Всё остальное тоже делает
  `A38_fnc_supportTick` из `fn_serverLoop`: решение, списание, спавн, проверка донесений, кошелёк, доверие.
- Функции с защитой `{isRemoteExecuted}` (`sofWorldSpawn`, `sofWorldTrust`, `sofWorldIntel`, `sofWorldStrike`) нельзя вызывать
  из remote-exec контекста через `call`.
- Остальные серверные функции `sofAct`, `sofSupport`, `sofOps`: первая строка `if (!isServer || {isRemoteExecuted}) exitWith {};`.
  Клиентские (`sofActClient`, `sofActDiary`, `sofActRoe`): `if (!hasInterface || {isRemoteExecuted && {remoteExecutedOwner != 2}}) exitWith {};`.
  Статический тест проверяет эти строки.
- `CfgRemoteExec`: `Functions mode = 2`, `Commands mode = 0`. Удалённо команды не вызывать, только функцию миссии. Режим открывает клиентам любую функцию, поэтому `serverInit`, `serverLoop`, `operationsTick`, `strategicTick`, `macsRp`, `macsEvent`, `macsDirective`, `playerReward` отказывают удалённому вызову первой строкой (`if (!isServer || {isRemoteExecuted}) exitWith {};`), а `walletAdd` принимает из удалённого вызова только списание со счёта самого вызвавшего: покупка и постройка идут внутри него.
- В цепочке `fn_serverLoop` нет `sleep` и `waitUntil`. Через `spawn` идут только `A38_fnc_supportFire` и `A38_fnc_sofActBeat`,
  они **не пишут в состояние войны**. `A38_WORLD_ASSETS` пересобирается в `fn_sofWorldTick`, поэтому `sofWorldSpawn` — только из потока цикла.
- **Время.** Все секунды поддержки и сцен — **реальные**. `nextAt = A38_NOW + regenSec * A38_TIMESCALE`,
  `untilNow = A38_NOW + 600 * A38_TIMESCALE`. Жизнь отрядов, самолётов, прикрытия — по `diag_tickTime`.
  Расчёт времени до готовности для игрока — делением на `A38_TIMESCALE`.
- **Чистые функции** (`PURE`): без hashmap, `sort`, движковых команд. SQF-VM не знает `forEachReversed`, `regexFind`, `forceUnicode`,
  `trim`, `getDir`, `getPos`, `surfaceIsWater`, `mapGridPosition`, `selectRandomWeighted`. В нём `toLower` не меняет кириллицу,
  `count`, `select [a,b]` считают байты. Основы слов пишутся строчными, входы тестов — строчными, срезов текста по длине в чистых функциях нет.
- Файл меняет только его владелец (раздел 15). Новые файлы и классы создаёт только координатор.

## 5. Этапы фазы I

`A38_EXT["SOF_ACT"]` = `[stage, stageDone, totalDone, firstShots, evidence, counted, stageAt, line, beats, deadLeads, engaged, heldMask]`

| № | Поле | Значение |
|---|---|---|
| 0 | stage | 1..4 этапы, 5 акт завершён |
| 1 | stageDone | засчитано на этапе |
| 2 | totalDone | всего засчитано |
| 3 | firstShots | группа ГУР открыла огонь первой, этапы 1–2 |
| 4 | evidence | 0..3, шаг линии репортёра |
| 5 | counted | ID засчитанных и закрытых операций этапов, до 64 |
| 6 | stageAt | `A38_NOW` начала этапа |
| 7 | line | `"GUR"` или `""` |
| 8 | beats | сыгранные биты, до 64 |
| 9 | deadLeads | коды `NORTHSHORE`, `REPORTER_3`, если их главный человек погиб |
| 10 | engaged | бит `S2_ENGAGED` случился |
| 11 | heldMask | 1 — HELD1 приближён, 2 — HELD2 |

`line = "GUR"`, когда хотя бы один профиль `A38_EXT["SOF"]` имеет origin `UA`.

**Пока `A38_EXT["SOF"]` пуст**, `sofActTick` только публикует `A38_ACT_PUBLIC`: операций этапа не создаёт, битов не играет. Первая
выдача и `INTRO` идут после первого профиля. `HOLD` публикуется как раньше. Принятые операции свой текст не меняют; `A38-ACT-*` с пустым
`OP_PLAYERS` при смене `line` на этапах 1–2 пересоздаются.

Сюжетная таблица — чистая:

```
[stage, line, deadLeads] call A38_fnc_sofActPlan -> [title, brief, need, rows]
row = [code, kind, sector, cat, title, brief, importance, difficulty, params]
[0, ""] call A38_fnc_sofActPlan -> [10]   // сумма need для тестов и интерфейса
```

`cat` — `"MAIN"` или `"SOF"`. `brief` может содержать `%1` — имя фактического сектора. `params` — плоские пары настроек (раздел 8).

| Этап | Рабочее название | need | Операции |
|---|---|---|---|
| 1 | «Чужая война» | 2 | `SHARDS` SOF_INTEL W_NULLARBOR; `CONSUL` SOF_EVAC W_LEONORA (1 человек, dest BASE); `EYES` SOF_RECON W_NULLARBOR |
| 2 | «Северный берег» | 1 | `NORTHSHORE` SOF_EVAC NW_WILLARE (3 человека, hot, dest BASE, грузовик AUS в 400 м от здания к базе) |
| 3 | «Рубеж» | 3 | `POST_N` SOF_HOLD W_LEONORA; `POST_S` SOF_HOLD W_NULLARBOR; `HUNT_N` SOF_HUNT W_LEONORA; `HUNT_S` SOF_HUNT W_NULLARBOR; `REPORTER_1` SOF_INTEL W_NULLARBOR |
| 4 | «За линией» | 4 | `FUEL` SOF_DEMOLISH NW_WILLARE (охрана); `MAST` SOF_DEMOLISH C_COOBER (генератор, охрана, вышка цела); `CENTRE_A` SOF_RECON C_PINEGAP; `CENTRE_B` SOF_RECON C_ALICE; `CORRIDOR_W` SOF_CORRIDOR W_LEONORA; `CORRIDOR_S` SOF_CORRIDOR W_NULLARBOR; `REPORTER_2` SOF_INTERCEPT C_COOBER 83,5 МГц; `REPORTER_3` SOF_EVAC C_ALICE (1 человек, dest NEAR) |

ID операции этапа: `A38-ACT-<code>`, `OP_DEADLINE = A38_NOW + 1e7`, `OP_DATA = [false, 0, [], "", false, code, 0, params, 0, []]` — сразу 10 элементов.

**Что засчитывается.** Только если `OP_DEADLINE >= stageAt` и ID нет в `counted`:

- этапы 1–2: операции своего этапа;
- этапы 3–4: операции плана этапа; `SOF-SIDE-*`; категории DEF, OFF, RECON, AIR, LOG, HUM, SPEC и `A38-COALITION-LEONORA/NULLARBOR` — только
  если принявший игрок пробыл в секторе не меньше 120 реальных секунд. `fn_operationsTick` ведёт несохраняемый `A38_ACT_PRESENCE[opId]`.
- `A38-COALITION-HOLD` не считается никогда.

```
[state, ops, now, need, worked] call A38_fnc_sofActStep -> [state, events]
events: ["COUNTED", id] | ["STAGE", newStage] | ["ACT_END"]
```

**Жизнь операций этапа.**

- Предлагается, только если ID нет в `A38_OPS` и `counted`. После FAILED/EXPIRED — повтор через 600 с `A38_NOW`, если код не закрыт.
- `fn_operationsGenerate`: сохраняет завершённые `A38-ACT-*`, не считает их в лимите 12.
- При смене этапа непринятые операции прошлого этапа получают EXPIRED без штрафа; принятые доигрываются.
- Линия репортёра сквозная: `REPORTER_(n+1)` предлагается только при `evidence >= n`, на этапах 3–4 и в фазе II, пока `evidence < 3`. Смена этапа её не закрывает.
- Если `C_COOBER` нет в `A38_RADIO_PUBLIC`, `sofActTick` меняет вид `REPORTER_2` на SOF_INTEL.
- Если сектор `POST_*`, `HUNT_*`, `CORRIDOR_*` не у НАТО при создании, `OP_SECTOR = W_PERTH`, `OP_POS` — точка на дороге в 2500 м от Перта к потерянному сектору.
  Активная непринятая при потере сектора пересоздаётся так же, принятая завершается EXPIRED без штрафа.
- Гибель главного человека `NORTHSHORE`/`REPORTER_3`: код в `deadLeads`; план возвращает другую строку (NORTHSHORE: записи у второго гражданина, он первый в `names`, людей двое; REPORTER_3: найти карту памяти и напарника репортёра).

`sofActTick` вызывается из `fn_sofStoryTick` при фазе ≥ 1. При фазе 2 он делает только проверку HELD, биты, линию репортёра и публикацию.

Побочная ротация `_secondary` работает при `_phase != 1 || {stage >= 3}`. Строки `[-3]` (`WATCH`, `LIFELINE`, `LISTENER`) переходят в неё; заголовок «До рассвета» убрать.
Тексты `_secondary`, `LEONORA`, `NULLARBOR`, `HOLD` живут в чистой `A38_fnc_sofActTexts` (`[] -> [secondaryRows, leonoraRow, nullarborRow, holdRow]`), логика в `fn_sofStoryTick`.

Публикация: `A38_ACT_PUBLIC = [stage, title, stageDone, stageNeed, totalDone, totalNeed, line, phase, engaged]`, `A38_ACT_FORBIDDEN`, `A38_ACT_PINNED`.

**Биты.** Чистая `[beat, line, ctx] call A38_fnc_sofActLines -> [[channel, callsign, text, pauseAfterSec], ...]`, `ctx = [firstShots, evidence, deadLeads, counted]`.
`beat`: `INTRO`, `S1_DONE`, `S2_START`, `S2_ENGAGED`, `S2_DONE`, `S3_DONE`, `S4_START`, `ACT_END`, `LANDING`, `HOLD_RELEASE`, `FIRST_SHOT`, `REPORTER_EVIDENCE`.
`sofActBeat` идёт через `spawn`, биты играются одной очередью без наложения. Бит заносится в `beats` только при непустом списке игроков НАТО с `A38_sofReady`;
без игроков он ждёт. Опоздавший в кооперативе получает текст через `sofActDiary`.

**Пролог и хроника.** `[line] call A38_fnc_sofActPrologue -> [[заголовок, текст], ...]` чистая. Показывает `sofActClient` один раз после `sofApply` с новым профилем,
постраничное окно на `RscDisplayEmpty`, как в `fn_sofChoose`. `sofActDiary` пишет запись «Хроника: 1–8 ноября» и записи этапов. Для `GUR` обязательно: договор, не союз; 1, 3, 4 ноября; глушилки; Киев не отвечает; решение действовать само; правило не стрелять первыми.

**Первыми не стреляем** (только `line == "GUR"`, этапы 1–2, пока `engaged == false`):

- `sofActRoe` ставит группе игрока UA `setCombatMode "GREEN"`, с `S2_ENGAGED` или этапа 3 — `"YELLOW"`. Выполняется там, где группа локальна.
- В `fn_sofStoryInit`: `addMissionEventHandler ["EntityKilled", ...]` с `params ["_killed","_killer","_instigator"]`. Стрелок: `_instigator`, иначе `_killer`, для техники `effectiveCommander`. Сторона жертвы: `side group _killed`.
- Случай считается, если стрелок из группы игрока с профилем UA, жертва `east`/`independent`, `combatBehaviour (group _killed) != "COMBAT"`, у формации `A38_NOW - F_CONTACT >= 60`, у группы нет `A38_hostile`.
- Группы горячих сцен и `SOF_HOLD` ставят `A38_hostile = true` и создаются в COMBAT.
- Первый случай играет `FIRST_SHOT`. Если при завершении этапа 2 `firstShots == 0`, премия 150 ОС всем, у кого принята засчитанная операция этапов 1–2, и +10 доверия (`A38_fnc_supportTrust`).
- При `line == "GUR"` на этапах 1–2 не предлагаются `LEONORA`, `NULLARBOR`; `fn_operationsGenerate` получает 8-й параметр `_noCombat` и не создаёт DEF и OFF.

## 6. Контингенты, старт и темп войны

`data/campaignStart.sqf`:

- дата `[2038, 11, 8, 6, 0]`, индекс 10 политики (`P_WUNITY`) = 60;
- `["NW_WILLARE", 0, 45, "FIGHTING", 15, 35, 70, 55]`;
- новые строки формирований:
  `["AUS", 0, "GAR", 12, 20, 40, 35, "NW_WILLARE", "WCOM"]`,
  `["SEPMIL", 2, "INF", 16, 20, 60, 65, "NW_WILLARE", "GCOM"]`,
  `["SEP", 2, "MOT", 14, 20, 65, 60, "NW_WILLARE", "GCOM"]`,
  `["UA", 0, "INF", 40, 60, 85, 60, "W_PERTH", "UA_HOLD"]`;
- PLA INF 30 из Уилларе — в `N_DARWIN`. PLA MECH остаётся с целью `W_LEONORA`;
- участники учений около 65%: US 13/20, USMC 10/16, UK 10/16, FR 8/12, CA 6/10, готовность 60, мораль 55;
- `F_STR` — люди. `UA_HOLD` не выбирается в `_isAvailable`; `sofActTick` ставит `WCOM` на этапе 3. До этого её нет среди доноров и в показателе `infantry`
  (`supportCaps`, `supportGround`, `fn_playerService`), игрок не может ею командовать (`fn_playerCommand`).

Западные контингенты:

```
[ 7200, "USMC", "MECH", 14, "W_PERTH", "QRF1", "W_NULLARBOR"],
[10800, "UK",   "INF",  14, "W_PERTH", "QRF2", "W_NULLARBOR"],
[14400, "CA",   "INF",  10, "W_PERTH", "QRF3", "W_LEONORA"],
[1e9,   "US",   "MECH", 24, "W_PERTH", "MAIN", "W_LEONORA"],
[1e9,   "USMC", "MECH", 20, "W_PERTH", "MAIN", "W_NULLARBOR"],
[1e9,   "UK",   "INF",  12, "W_PERTH", "MAIN", "W_NULLARBOR"],
[1e9,   "US",   "ARM",  24, "W_PERTH", "HELD1", "W_LEONORA"],
[1e9,   "UK",   "ARM",  20, "W_PERTH", "HELD1", "W_LEONORA"],
[1e9,   "FR",   "MECH", 24, "W_PERTH", "HELD1", "W_NULLARBOR"],
[1e9,   "DE",   "ARM",  20, "W_PERTH", "HELD2", "W_NULLARBOR"],
[1e9,   "CA",   "MECH", 20, "W_PERTH", "HELD2", "W_LEONORA"],
[1e9,   "UA",   "MECH", 24, "W_PERTH", "HELD3", "W_NULLARBOR"]
```

`[commands, tags, now, firstDelay, delayStep] call A38_fnc_sofActSchedule -> commands`: строкам SIDE_W с тегом из `tags` ставит `t = min(t, now + firstDelay + i * delayStep)`.
Значения задержек — реальные секунды × `A38_TIMESCALE`.

| Событие | Что приближается |
|---|---|
| Этап 2 завершён | QRF1: 600, шаг 0 |
| Этап 3 завершён | QRF2, QRF3: 600, шаг 600 |
| Акт завершён | MAIN: 900, шаг 300 |
| Фаза II и (`evidence >= 3` или `A38_NOW >= landedAt + 14400 * A38_TIMESCALE`) | HELD1: 1800, шаг 600; бит `HOLD_RELEASE` |
| Фаза II, `evidence >= 3` и `P_WUNITY >= 70` | HELD2: 2400, шаг 600 |
| HELD3 | не планируется |

`landedAt` — третий элемент цепочки COALITION. Успех `REPORTER_3` даёт `["POLITICS", P_WUNITY, 10]` (и при линии `deadLeads`), `evidence = 3`, бит `REPORTER_EVIDENCE`.

Фаза II начинается при фактической высадке первой строки MAIN (`fn_arrivalsStep`). Текст события: дошла только часть сил. Бит `LANDING`.
При переходе в фазу II с `evidence == 0` строки HELD остаются на 1e9, `HOLD_RELEASE` не звучит. Это покрывает тест.

**Темп.** `A38_fnc_strategicDecide` получает необязательный 10-й параметр `_forbidden`. `fn_strategicTick` передаёт его **для SIDE_E и SIDE_G**, хранит в `A38_ACT_FORBIDDEN`:

| Этап | `_forbidden` |
|---|---|
| 1–2 | `["W_PERTH","W_LEONORA","W_NULLARBOR","NW_WILLARE"]` |
| 3 | `["W_PERTH"]` |
| 4 | `["W_PERTH"]`, пока `A38_NOW < stageAt + 7200 * A38_TIMESCALE`, затем `[]` |
| 5, до высадки | `["W_PERTH"]` |
| фаза II | `[]` |

- `fn_activityPlan` пропускает сектора из списка; `fn_macsDispatch` возвращает `[]` для вражеской стороны с такой целью.
- `fn_operationsGenerate` не создаёт DEFEND по секторам из `_forbidden`.
- `A38_ACT_PINNED = ["NW_WILLARE"]` при stage ≤ 2, иначе `[]`. `fn_controlStep` получает необязательный 5-й параметр `_pinned`: контроль не ниже 15, владелец не меняется.
- Поражение на этапах 1–3 намеренно недостижимо.
- `_defense` в `fn_strategicTick` истинно только пока W_PERTH у НАТО. Если Перт потерян, НАТО может наступать только на W_PERTH; `fn_macsDispatch` снимает запрет для этой цели; MAIN садится после возврата.
- Цель баланса: Перт и хотя бы один подступ у НАТО до конца этапа 3 на x1 и x8. Тесты гоняют оба темпа.

`HOLD`: при MAIN ≥ 1e8 срок показывается как «срок высадки неизвестен». Успех — при переходе в фазу II.

События (`data/events.sqf`): `_compare` в `fn_eventsEvaluate` получает `!=`. `S2_SECOND_WAVE` — условие `["CHAIN","COALITION","!=",1]`, только `ADD_ARRIVAL 0, 1800, "US", "MECH", 14`.
`S5_INTL_EXPAND` — без западного `ADD_ARRIVAL`. `S4_INQUIRY_OPEN` — условие `["CHAIN","COALITION","!=",1]`.

Старые сохранения: фаза 0 или 2 и `stage < 5` → `stage = 5` без битов, активные `A38-ACT-*` → EXPIRED. `supportCaps` считает фазу 0 как II. Сохранение сборки до Акта (нет `SOF_ACT`, `NW_WILLARE` не у НАТО) закрывает акт сразу и в фазе I: тексты акта говорят о 8 ноября и о гарнизоне в Уилларе. Состояние, потерянное в сохранении этой сборки, начинается с `stageAt = 0`: уже выигранные операции засчитываются заново. `A38_ACT_CLOSE` кладёт в `beats` метку `ACT_CLOSED:<последний сыгранный этап>:<сыгранных битов>`; дневник не показывает закрытое этой меткой, а при нуле сыгранных этапов нет и хроники, пролога и текста брифинга о 8 ноября. Принятые задачи снимаются с карты, в журнал идёт событие.

## 7. Донесения и поддержка

### 7.1 Состояние

`A38_EXT["SUPPORT"] = [ledger, trust, seen, rate]`: `ledger = [[key, stock, nextAt], ...]`, `trust = [[uid, value], ...]` (0..100, новый игрок 50), `seen = [[key цели, until], ...]`, `rate = [[uid, [моменты подтверждений]], ...]`, оба по `A38_NOW`.
`key`: `SQUAD`, `ARMOR`, `ARTY`, `MLRS`, `CAS`, `INTERCEPT`. Доверие меняется только через `[uid, delta] call A38_fnc_supportTrust`.

Публичное: `A38_SUPPORT_PUBLIC = [[key, stock, max, readySec, code], ...]`, `A38_SUPPORT_TARGETS = [[id, kind, pos, untilNow], ...]`; публикация раз в 15 с внутри `supportTick`. Цели на карте — глобальные маркеры сервера, как `fn_evidenceTick`.

### 7.2 Возможности НАТО — чистая

```
[sectors, forms, commands, politics, phase, stage] call A38_fnc_supportCaps -> [[key, max, regenSec, code], ...]
```

Показатели: `air` — Перт у НАТО и `S_SUPPLY` Перта ≥ 30; `supply` — `S_SUPPLY` Перта; `infantry` — есть живая западная формация INF/MOT/GAR не физическая с `F_STR ≥ 12` в секторе с угрозой < 60;
`heavy` — сумма `F_STR` западных MECH и ARM + половина MOT; `donor` — есть живая MECH, ARM или MOT с `F_STR ≥ 6` в секторе с угрозой < 60; `fires` — есть западный сектор со снабжением ≥ 25; `unity` — `P_WUNITY`. Фаза 0 = как II.

| key | max | regen, реальные с | Условие, иначе code |
|---|---|---|---|
| SQUAD | 1, в фазе II 2 | 1500 | `infantry`, иначе `NO_RESERVE` |
| ARMOR | 0 на этапах 1–2; 1 с этапа 3; +1 при heavy ≥ 40; +1 при heavy ≥ 80 | 2400 | `max > 0` и `donor`, иначе `NO_HEAVY` |
| ARTY | 1; +1 с этапа 3; +1 в фазе II | 1500 | `fires`, иначе `NO_SUPPLY` |
| MLRS | 0 на этапе 1; 1 с этапа 2; +1 в фазе II | 2700 | `supply ≥ 40`, иначе `NO_SUPPLY` |
| CAS | 1; +1 с этапа 3; +2 в фазе II | 2400 | `air`, иначе `NO_AIRBASE` |
| INTERCEPT | 1; +1 с этапа 3; +2 в фазе II | 1800 | `air`, иначе `NO_AIRBASE` |

`unity < 50` — регенерация в 1,5 раза медленнее. Запас не превышает max.

### 7.3 Решение штаба — чистая

```
[key, capRow, stock, nextAt, now, ctx] call A38_fnc_supportDecide -> [granted, reason, etaSim]
ctx = [hasPoint, inRange, reachable, friendlyDist, confirmed, populated, perthThreat, trust, neutral, airBusy]
```

Порядок причин: `NO_POINT`, `<code>`, `NEUTRAL`, `LOW_TRUST`, `OUT_OF_RANGE`, `NO_ROUTE`, `DANGER_CLOSE`, `CIVILIANS`, `BUSY`, `NO_STOCK`, `PRIORITY`. Иначе `OK`.

- `NEUTRAL`: ARTY, MLRS, CAS для профиля UA при `line == "GUR"` на этапах 1–2, пока `engaged == false`.
- `LOW_TRUST`: доверие < 20, только ARTY, MLRS, CAS.
- `inRange`: ARTY 12 км, MLRS 15 км от западного сектора со снабжением ≥ 25.
- `reachable` (SQUAD, ARMOR): цель в западном секторе, в связанном с западным или до 3,5 км от западного сектора.
- `DANGER_CLOSE`: союзник ближе 75 м (ARTY) или 120 м (MLRS) — всегда; ближе 150/250 м — если цель не `confirmed`.
- `confirmed`: точка не дальше 300 м от записи `A38_SUPPORT_TARGETS`.
- `CIVILIANS` (ARTY, MLRS, CAS): цель в радиусе сектора, не `confirmed`, доверие района ≥ −30.
- `BUSY`: лимит авиации `sofWorldSpawn` занят, нет нужного класса самолёта или снаряда, либо занят лимит наземной поддержки.
- `PRIORITY`: `perthThreat ≥ 60` и запас 1. `perthThreat = 0`, пока W_PERTH в `_forbidden`.

Запас списывается только при фактическом начале исполнения; сбой создания возвращает запас и силы.

### 7.4 Связь

`[unit] call A38_fnc_supportLink -> [ok, delayFactor]`: `ok`, если игрок в зоне западного ретранслятора из `A38_RADIO_PUBLIC`, либо постройка `COMMS` до 8 км, либо живой боец с `A38_sofRole == "Радист"` его группы ближе 60 м (тогда `delayFactor = 1.4`). Рация или анализатор обязательны (`A38_fnc_sofRadioKit`).

### 7.5 Донесение

```
[unit, kind, point, text, via] call A38_fnc_supportReport
kind: "INF" | "ARM" | "AIR" | "AD" | "ARTY" | "LOG" | ""    via: "TABLET" | "RADIO"
```

- Снимок делается сразу при разборе очереди. Кандидаты — живые `east`/`independent`, не больше 24 проверок видимости.
- Наземные: до 450 м от точки. Авиация: при `source` `GRID`, `SECTOR` или отметке на карте — до 2000 м от точки; иначе в секторе ±30° от азимута взгляда, до 6000 м от наблюдателя.
- Наблюдатель: игрок, боец его группы или БПЛА. Наземные: 1600 м и видимость `lineIntersectsSurfaces [_a, _b, _ign1, _ign2, true, 1, "VIEW", "GEOM"]` пустой и `!terrainIntersectASL`, для цели `aimPos`, для наблюдателя `eyePos`. Авиация: 6000 м, только рельеф.
- Типы, по порядку: `artilleryScanner > 0` → ARTY; `A38_fnc_shopCategory` `AA` → AD, `ARTILLERY`/`MLRS` → ARTY; `CAManBase` → INF; `Tank` → ARM; `Car` с турелью → ARM; прочие `Car`, `Ship` → LOG; `Air` → AIR; прочие `StaticWeapon` → ARTY.
- Ключ цели: `"F:" + A38_fid`, если есть; иначе `"R:" + A38_repId`, серверный номер на группе (люди) или машине, через `A38_REP_SEQ`, без публикации. `netId` не использовать: нет в одиночной игре.
- Реестр общий на сервер, 900 с, сохраняется вместе с лимитом подтверждений; ключи `R:` живут одну сессию. Дубль: 0 снабжения, 0 доверия, отметка и разведка не меняются, штаб отвечает «уже есть».
- Ответ через `45 + random 60` с × `delayFactor`: строка очереди с `dueAt`, без `sleep`.

```
[kind, matchedKind, count, closeness, trust, duplicate] call A38_fnc_supportValue -> [credits, reliability]
```

База: INF 18, LOG 22, ARM 32, AIR 30, ARTY 38, AD 42. `count`: +3 за каждые 4 бойца или +5 за машину, до +18. `closeness` 0..1 множит на 0,6..1. Несовпадение типа ×0,6. Доверие ×(0,8 + trust/250). Итог 10..70, дубль 0.

Подтверждено: кошелёк, +4 доверия, разведка сектора ≥ 70, цель в `A38_SUPPORT_TARGETS` на 600 с. Не подтверждено: −6 доверия. Очки службы не идут. Не больше 4 подтверждённых за 600 с на игрока, между донесениями 20 с.

### 7.6 Запрос и исполнение

```
[unit, key, point, text, via] call A38_fnc_supportRequest
```

Кулдаун 30 с. Спавн, запас, `F_STR`, политика, доверие — только в `supportTick`. Удары планируются через `spawn supportFire`, эффект на формации ставится в очередь и применяется на следующем проходе.

- **SQUAD**: 8 бойцов пула фракции донора, на грузовике (`select 9`) или машине (`select 4`). На дороге со стороны западного сектора, дальше 1500 м от игроков. Формация-донор −8 `F_STR`, при сбое возвращается. `SAD` на цель. Живёт 1500 с, затем уходит и удаляется вне видимости.
- **ARMOR**: при `heavy < 40` — `select 5`, при `≥ 40` — `select 6`, иначе `select 5`. Экипаж `createVehicleCrew`, затем `(crew _veh) joinSilent (createGroup [west, true])`. Донор −3 `F_STR`.
- **ARTY**: 6 снарядов `Sh_155mm_AMOS`, разброс 60 м, интервал 4 с, подлёт 40–60 с.
- **MLRS**: 12 ракет `R_230mm_fly`, разброс 110 м, интервал 1,2 с, подлёт 55–75 с. Не `R_230mm_HE`: это подбоеприпас с разделением. Шаблон: `_s = createVehicle [_ammo, [x, y, 250], [], 0, "CAN_COLLIDE"]; _s setVectorUp [0,0,-1]; _s setVelocity [0,0,-150];`. `supportInit` проверяет `CfgAmmo`.
- **CAS**: вид `DOGFIGHT` в `sofWorldSpawn` (он даёт RED, COMBAT, SAD) с классом из `A38_WORLD_AIR select 0`, содержащим `cas`, 5-м аргументом. `reveal` целей. Живёт 280 с.
- **INTERCEPT**: вид `DOGFIGHT`, класс с `fighter`. `reveal` авиации ОСПД. `A38_SUPPORT_CAP` `[pos, untilDiag]` на 280 с: пока действует, `fn_sofWorldTick` не запускает CAS/CRUISE по цели в 3 км от позиции.
- Строка `A38_WORLD_ASSETS` поддержки получает 8-й элемент `true`, `fn_sofWorldTick` не применяет к ней условие `_far`.
- Виртуальный эффект: ARTY/MLRS/CAS снимают 4/6/5% `F_STR` у вражеских формаций до 600 м от точки, не более двух, не ниже 1. В населённом районе без `confirmed` — −6 к доверию района, −1 `P_CIVIL`.
- Одна наземная поддержка на игрока, не больше 2 на сервер.

`fn_playerService`: проверка резерва заменяется проверкой формации-донора, как SQUAD. Резерв НАТО съедается снабжением за первые минуты.

### 7.7 Точка и текст

`[text] call A38_fnc_supportParse -> [intent, kind]`, чистая. `intent`: `REPORT`, `SQUAD`, `ARMOR`, `ARTY`, `MLRS`, `CAS`, `INTERCEPT`, `NONE`. Для рации без LLM и как подстраховка.

`[unit, text, point, via] call A38_fnc_supportPoint -> [pos, source]`, `source`: `GRID`, `SECTOR`, `SELF`, `MAP`, `LOOK`, `NONE`, `BAD_GRID`. Порядок: квадрат из текста (как `fn_sofRadioResolve`, до 25 км) → название сектора по основе → «ко мне», «к нам», «сюда» → `point` → `A38_supLook` не старше 30 с (TABLET) или 180 с (RADIO) и не дальше 3000 м от игрока → `NONE`. Текст, который пытается дать квадрат и не может (неверный квадрат, пять цифр и больше, слово «квадрат»), даёт `BAD_GRID`: штаб отвечает отдельной строкой, ни отметка, ни взгляд квадрат не подменяют. На планшете то же для любого непустого поля, в котором нет района и «ко мне».
Проверка `pos`, `point`, `azimuth`: типы, `finite`, границы `worldSize`, суша.

`[unit, pos, azimuth, uav] call A38_fnc_supportLook` — клиент вызывает в начале `fn_terminal`, `fn_sofRadioOpen` и в действии рации перед `JLC_fnc_radioOpen`. `uav` — `getConnectedUAV player`, принимается при `alive`, `side == west`, `unitIsUAV`. Клиент точку не подрезает: дальнюю отвергает `supportPoint`.

Строки — чистая `[event, key, arg] call A38_fnc_supportLine -> text`. `event`: `ACCEPT`, все причины, `REPORT_OK`, `REPORT_NO`, `REPORT_DUP`, `REPORT_SENT`, `LINK`, `SHOT`, `SPLASH`, `ONSTATION`, `ARRIVED`, `DONE`.

## 8. Новые виды сцен

`OP_DATA`: `[done, phase, dest, ownerUid, failed, code, doneAt, params, progress, nearUids]`, у сцен ещё `[10]` — что переживает загрузку: SOF_EVAC `[последняя позиция, индексы погибших имён]`, SOF_HUNT выбывшие, SOF_CORRIDOR отправленные засады. Для SOF_EVAC `dest` до посадки — здание людей. После загрузки люди ждут на своём месте, лидера ведёт туда задача; там же ждёт новый грузовик, а горячая часть идёт дальше, если место не дальше 1500 м от точки операции. Диверсанты после загрузки идут заново, их таймер сброшен. `fn_sofSceneTick` для новых видов только добавляет ID в `_live` и вызывает `A38_fnc_sofOpsScene`, общая ветка создания объектов для них не идёт.

- Бойцы и группы сцены — в `A38_SOFOPS_SCENES`, их убирает `sofOpsScene`. В `A38_SOF_OBJECTS` лежит только `[объект действия, grpNull, seenAt]`.
- Для SOF_EVAC `fn_sofInteract` проверяет `A38_sofOp` объекта, а не равенство первому объекту. Новые ветви `fn_sofInteract` ставят состояние в `OP_DATA` и не зовут функции с `{isRemoteExecuted}`.
- Спавн только рядом с принявшим игроком (900–1200 м). За проход создаётся одна группа. Лимит сцены 16 живых ИИ, общий лимит сцен 32/48/64 по `A38_Profile`; при превышении волна откладывается.
- `seconds` — реальные. `OP_DATA[8]` наращивает `sofOpsScene` по `diag_tickTime`.
- Награда видов SOF_EVAC, SOF_HOLD, SOF_HUNT, SOF_CORRIDOR: всем ACCEPTED, кто при завершении был ближе 500 м к сцене (`OP_DATA[9]`), а не только `_data[3]`.

Виды:

- **SOF_EVAC** `params: ["people", n, "names", [...], "dest", "BASE"|"NEAR", "hot", bool]`. Люди в здании (`nearestObjects`, позиции здания) или рядом с точкой. Действие задачи у любого → подготовка на сервере (`enableAI`, поведение), затем `joinSilent` в группу игрока. Флаг `A38_sofEvac` (публичный): такие юниты исключаются в `fn_sofRadioAction`, `fn_sofRadioDispatch`, `_squad` в `fn_sofRadioClient`, счётчике `fn_rpContext`; для них `fn_rpContext` даёт персону гражданского и пустой список действий.
  `BASE` — у `A38_base`, `NEAR` — 900 м к базе. Успех: живые ближе 40 м к точке (или в машине ближе 60 м) и жив первый. Гибель первого — провал и `deadLeads`; других — успех с `OP_DATA[8]` = погибшие.
  `hot`: 2–3 группы ОРА, всего до 16, в COMBAT, `A38_hostile`; обстрел района не ближе 60 м от игроков и эвакуируемых (снаряды как в 7.6, но не через очередь поддержки); пролёт `FLIGHT` ОСПД; бит `S2_ENGAGED` при первых потерях, попаданиях или выстрелах. Завершение: `moveOut`, `joinSilent (createGroup [civilian, true])`, удаление вне видимости.
- **SOF_HOLD** `params: ["seconds", 420, "waves", 3]`. Застава и 6 союзников фракции старшей формации НАТО в секторе, иначе AUS. Волны по 4–6 бойцов ОСПД/ОРА, `A38_hostile`. Таймер идёт, когда принявший ближе 300 м. Успех — таймер вышел, застава жива. Провал — союзники погибли и игрока нет в зоне 120 с.
- **SOF_HUNT** `params: ["team", 5, "seconds", 600, "side", "E"|"G"]`. Диверсанты появляются у дороги в 1000–1400 м от объекта (`Land_DataTerminal_01_F` или ящик) и идут к нему. Успех — не осталось живых с `!captive _x`. Провал — живые у объекта дольше 120 с: район −15 снабжения.
- **SOF_CORRIDOR** `params: ["trucks", 2, "seconds", 480]`. Гражданские машины идут от сектора к базе по точкам `nearRoads`, засады ОРА. Успех — хотя бы одна дошла или время вышло при живой машине. Провал — все уничтожены. Доверие начисляется в `fn_sofWorldTick` (список видов в строке начисления, для SOF_CORRIDOR +8).
- **SOF_DEMOLISH с охраной** `params: ["guards", 6]`: `A38_fnc_sofOpsGuards` ставит охрану.

Итоги видов — в `fn_operationsUpdate` (чистая: никаких `sofWorldTrust`). Текст «Проводник погиб…» теперь зависит от вида. Успех `REPORTER_3` — эффект `["POLITICS", P_WUNITY, 10]`.

## 9. Интерфейс

**Планшет.** Вкладка `SERVICES` → режим `HQ`, подпись «Штаб» (`A38_fnc_terminal ["SERVICES"]` ведёт туда же).

- Строки с префиксами данных: `INFO:` этап и возможности; `REP:<kind>` шесть видов донесений; `SUP:<key>` шесть видов поддержки со статусом («готово», «2 залпа», «через 14 мин», причина); `SVC:<id>` прежние службы.
- Поле поиска в режиме `HQ` — квадрат: `onKeyUp` сохраняет текст и обновляет деталь (`terminalSelect`), без `terminalFill`, фильтр строк не применяется. `SearchLabel` получает `idc = 38008`, подпись меняется на «Квадрат».
- Кнопки: «Передать»/«Запросить», «Точка на карте», «Сбросить точку». Клик по карте: планшет закрывается, открывается карта, один клик сохраняет `A38_SUPPORT_POINT` и возвращает вкладку «Штаб». Источник `MAP`.
- Планшет запоминает точку взгляда при открытии только для показа в детали. Явный `point` — лишь отметка на карте; без неё сервер берёт `A38_supLook` с источником `LOOK`, лимитом 30 с и сектором для авиации.
- Деталь строки: выбранная точка, запас, срок, почему нельзя. Заголовок «Операции» содержит этап, фильтр «Основная сюжетная ветка» показывает операции этапа.

**Рация.** `fn_sofRadioPanel`: режимы `REPORT` («Донесение штабу») и `SUPPORT` («Запрос поддержки»), текст обязателен, частота 79,4. `fn_sofRadioAction` разбирает `supportParse`. `fn_sofRadioDispatch`: первая строка `if (!isServer) exitWith {};`.

**MACS.** Канал HQ получает ровно 8 команд: `HQ_MARK`, `HQ_REPORT`, `HQ_SQUAD`, `HQ_ARMOR`, `HQ_ARTY`, `HQ_MLRS`, `HQ_CAS`, `HQ_INTERCEPT`. `HQ_REINFORCE` убрать. `fn_macsRp` зовёт `supportReport`/`supportRequest`, `via = "RADIO"`, `text` — слова игрока.

Бюджет контекста (транспорт отбрасывает запросы больше 7900 байт): описание команды ≤ 120 символов, строка `situation` ≤ 150, `persona` ≤ 200.
`situation` строго: 1 этап и возможности НАТО; 2 подтверждённые цели; 3 контакты, не больше 2; 4 план штаба; 5 указания; 6 доверие.
`story`: 1 статус группы; 2 ГУР, Киев, нейтралитет; 3 что штаб может и не может; 4 запрет обещать.

`bridge/rp.js`: `validateRp` — `actionable` учитывает `intent === "report"` для `HQ_REPORT` на HQ; `SAY.headquarters` — строки новых ключей, без `HQ_REINFORCE`; в `SPEECH_STYLE.HQ` и описание `HQ_REPORT`: «Выбирай при любом докладе о противнике, даже без просьбы». `KEYWORDS` не трогать: без LLM работают планшет и `supportParse`. Тест транспортного лимита расширить до 8 ключей. Копию V1 в `JevLuna_Commander/missions` не менять.

Мост не решает за штаб: слова LLM не обещают выполнение, решение присылает миссия отдельной строкой.

## 10. Сюжет

Переписывается **весь** текст сюжета, не только новый: `fn_sofStoryPlan`, `fn_sofActTexts`, все восемь досье `fn_sofOrigin` (от факта «группа на учениях с 1 ноября», события 3–8 ноября), `fn_briefing`.

- UA: заголовок «ГУР МО · группа …», без поручения от НАТО. `fn_sofApply`: для UA «Сержант ГУР МО».
- Живой русский, короткие фразы в эфире, усталые профессионалы. Без канцелярита, калек, пафоса, подмигиваний («первый завершённый вариант этой главы», «по игровому времени», «выбор делает группа, а не таймер», «квест», «миссия», «сценарий», «через меню»).
- Задача ясна: где, что сделать, что будет. Никаких реальных людей, без оскорблений народов.
- Вариант без `GUR` на этапах 1–2: «наши граждане», без нейтралитета.
- Персонажи (имена выбрать и держать через весь текст): дежурный «Перт», офицер связи НАТО, заместитель группы, свидетель и двое других граждан, репортёр и его напарник. Эли Уорд, Мэтт Коул, Ноа Рид остаются.
- Свидетель — один из трёх граждан Украины. Брифинг `NORTHSHORE` объясняет, почему он на севере: например, видел подготовку или вывез записи. Без разгадки.
- `LANDING` обязан сказать: дошла малая часть; в НАТО спорят о вводе сил; европейские правительства держат боеспособные части дома из-за угрозы РФ; срок следующей волны не подтверждён. Те же тезисы — в событии `fn_arrivalsStep`, в брифинге, в `fn_operationsUpdate` («В Перт дошла только часть сил НАТО.»), в `fn_rpContext`, в зачине LEDGER.
- Брифинг: без «06:55» и «через 55 минут»; фазы и этапы; вкладка «Штаб»; что такое ОСПД и ОРА.
- Разговоры бойцов — чистая `A38_fnc_sofActChatter` `[stage, line] -> pairs`.

## 11. Сохранения

Ключи `SOF_ACT`, `SUPPORT` — в белом списке `fn_serverInit` (сделано). Инициализаторы проверяют типы. `A38_SUPPORT_TARGETS`, `A38_SUPPORT_CAP`, `A38_ACT_PRESENCE`, живые группы не сохраняются. Старое сохранение загружается без ошибок.

## 12. Проверка

- Обновить тесты кампании, не ослабляя смысл. Числа формирований — по данным раздела 6. `coalition-opening`: перед высадкой вызвать `sofActSchedule` для MAIN; цикл дотягивается до неё.
- Новые тесты: ход этапов и подсчёт; первый тик без профилей; порядок репортёра; расписание; HELD при `evidence == 0`; возможности НАТО; SQUAD после 10 шагов `supplyStep`; каждая причина отказа; оценка донесения; разбор текста; защита Перта и подступов на x1 и x8; обходы защиты через `fn_activityPlan` и `fn_macsDispatch`; статика первых строк; статика `fn_sofSceneTick` для новых видов.
- Полный разбор всех SQF. Игру на экране не запускать: только серверный прогон `tools/run-v2-review.js` без `--client`.

## 13. Регистрация (выполнил координатор)

Классы и заглушки созданы до запуска исполнителей, `PURE` дополнен:

```
sofAct: sofActPlan, sofActLines, sofActTexts, sofActChatter, sofActPrologue, sofActStep, sofActSchedule,
        sofActInit, sofActTick, sofActBeat, sofActClient, sofActDiary, sofActRoe
sofSupport: supportCaps, supportDecide, supportValue, supportParse, supportLine, supportPoint, supportLink, supportLook,
            supportTrust, supportInit, supportTick, supportReport, supportRequest, supportFire, supportAir, supportGround
sofOps: sofOpsScene, sofOpsEvac, sofOpsHold, sofOpsHunt, sofOpsCorridor, sofOpsGuards, sofOpsSpawn
PURE: sofActPlan, sofActLines, sofActTexts, sofActChatter, sofActPrologue, sofActStep, sofActSchedule,
      supportCaps, supportDecide, supportValue, supportParse, supportLine
```

## 14. Точки вызова (выполнил координатор)

- `fn_serverInit`: `supportInit` до `sofStoryInit`; `fn_sofStoryInit` в конце вызывает `sofActInit` (ВОЙНА).
- `fn_serverLoop`: `supportTick` на каждом проходе; `controlStep` получает `missionNamespace getVariable ["A38_ACT_PINNED", []]`.

## 15. Владельцы файлов

| Владелец | Файлы |
|---|---|
| КООРДИНАТОР | `config/functions.hpp`, `fn_serverInit`, `fn_serverLoop`, контракт |
| ВОЙНА | `sofActStep`, `sofActSchedule`, `sofActInit`, `sofActTick`, `sofActBeat`, `sofActClient`, `sofActDiary`, `sofActRoe`; `data/campaignStart.sqf`; `data/events.sqf` (логика); `fn_arrivalsStep`, `fn_strategicDecide`, `fn_strategicTick`, `fn_controlStep`, `fn_sofStoryTick`, `fn_sofStoryInit`, `fn_operationsTick`, `fn_operationsGenerate`, `fn_eventsEvaluate`, `fn_activityPlan`, `fn_macsDispatch`, `initPlayerLocal.sqf`; `tests/australia2038.test.js` |
| ПОДДЕРЖКА | `functions/sofSupport/*` кроме `supportLine`; `fn_sofWorldTick`, `fn_playerService`; `tests/australia2038-support.test.js` |
| СЦЕНЫ | `functions/sofOps/*`, `fn_sofSceneTick`, `fn_sofInteract`, `fn_operationsUpdate`; `tests/australia2038-ops.test.js` |
| ИНТЕРФЕЙС | `fn_terminal`, `fn_terminalTab`, `fn_terminalFill`, `fn_terminalSelect`, `fn_terminalButton`, `config/dialogs.hpp`, `fn_sofRadioPanel`, `fn_sofRadioClient`, `fn_sofRadioAction`, `fn_sofRadioDispatch`, `fn_sofRadioOpen`, `fn_rpContext`, `fn_macsRp`, `fn_macsInit`; `JevLuna_Commander/bridge/rp.js` и его тесты; `tests/australia2038-client-qa.sqf`, `tools/run-australia2038-qa.js` |
| СЮЖЕТ | `sofActPlan`, `sofActLines`, `sofActTexts`, `sofActChatter`, `sofActPrologue`, `supportLine`, `fn_sofOrigin`, `fn_sofStoryPlan`, `fn_sofApply`, `fn_briefing`, тексты в `data/factions.sqf`, `description.ext` |
| ТЕРМИНЫ (после всех) | любой текст для игрока: термины, даты, вычитка; логику не меняет |

Нужна правка в чужом файле — опиши её в отчёте, координатор внесёт.
