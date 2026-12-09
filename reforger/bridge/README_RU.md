# Локальный мост LLM для Reforger

Это отдельный HTTP-адаптер; он не меняет файлы, сервисы и сохранения Arma 3. По умолчанию чат работает в тестовом режиме без обращений к моделям и без выполнения приказов. Действия кампании работают и в этом режиме: они не зависят от LLM.

Из корня `Architect War`:

```powershell
node reforger/bridge/server.js
node --test reforger/tests/bridge.test.js
node --test reforger/tests/campaign-service.test.js
```

Проверка состояния: `GET http://127.0.0.1:8098/health`.

Реальный провайдер подключается только явным запуском:

```powershell
node reforger/bridge/server.js --live --macs-root "C:\Users\Admin\Desktop\ИИ\JevLuna_Commander"
```

Выбирается основной агент роли `rp` по текущим правилам MACS (`mode=OPENWORLD`, `side=WEST`, `mission=Reforger2038`). При ошибке или отключённом агенте переключения на другую модель нет. Параметры `--side` и `--routing-mission` позволяют явно выбрать другой существующий контекст маршрутизации, например `--routing-mission Australia2038` для того же персонажного агента, который назначен кампании Arma 3. Настройки MACS читаются при запуске; после их изменения мост нужно перезапустить. Ключи читаются из существующего DPAPI-хранилища в память; в мод и журнал они не записываются.

## Контракт v1

`POST /v1/interpret`, заголовок `Content-Type: application/json`, UTF-8:

```json
{
  "requestId": "request-1",
  "sessionId": "everon-session-1",
  "channel": "SQUAD",
  "text": "Медик, останься здесь",
  "roster": [{"id": "R0", "name": "Смит", "role": "Медик"}],
  "targets": [{"id": "T0", "label": "Точка, указанная игроком"}],
  "context": {"map": "Everon", "phase": "Удержание плацдарма", "location": "Западный берег", "speaker": "R0: Смит", "history": []}
}
```

Ответ модели после валидации:

```json
{"requestId":"request-1","intent":"order","action":"HOLD","recipients":["R0"],"targetId":"","say":"Остаюсь здесь."}
```

`intent`: `order`, `conversation`, `report`, `conditional`, `unclear`. `action`: `NONE`, `MOVE`, `FOLLOW`, `HOLD`. Канал `NPC` и любой intent кроме `order` всегда дают `NONE`. Для `MOVE` нужен ID существующей цели. Координаты и исполняемые скрипты в ответах запрещены: цель хранится на игровом сервере. Группа и её состав должны повторно проверяться сервером при получении ответа. `requestId` и срок ожидания также проверяются в игре, чтобы запоздалый ответ не отменил новый приказ.

Лимиты: 32 бойца, 32 цели, 1200 символов сообщения, 600 символов ответа, 32 КиБ HTTP-тела, 4 одновременных запроса, ожидание ответа 20 секунд. Повтор того же requestId/sessionId возвращает тот же результат и не вызывает LLM снова. Изменённое содержимое с тем же ID отклоняется. Ошибки возвращают HTTP 4xx/5xx, action `NONE` и `error.code`. Ответы облака и секреты в текст ошибок не попадают.

История хранится в памяти: последние 12 обменов для сочетания sessionId/channel/speaker, не более 200 бесед. `speaker` должен включать устойчивый идентификатор персонажа, чтобы одноимённые NPC не смешивались. После перезапуска история исчезает; игровая сторона может передать до 12 обменов в `context.history` для восстановления.

HTTP слушает только `127.0.0.1`; в мультиплеере обращаться к нему должен игровой сервер, а не каждый клиент. Этот модуль проверен автономными тестами с подставными ответами. Компиляция Enforce Script, игровой UI и исполнение приказов проверяются отдельно в Reforger/Workbench. Сам по себе мост не добавляет в игру персонажей или миссий.
# Поле карты Enforce

Клиент Enforce передаёт `context.mapId`: имя `map` зарезервировано языком.
Мост принимает также старое `context.map` и нормализует оба варианта в контекст модели.
Противоречащие друг другу значения отклоняются.

## Контракт кампании для Enforce

`POST /v1/campaign`, `Content-Type: application/json`. Порт тот же, `127.0.0.1:8098`. Сервер не создаёт игровые сущности. Native runtime является доверенным источником результатов операций и появления купленной техники. Он должен проверять authority, владельца действий и фактическое состояние мира до отправки события. Этот endpoint не передаётся модели как инструмент и не вызывается обработчиком чата.

Единый DTO запроса совместим с `JsonApiStruct.RegV`: все поля могут присутствовать при каждом действии. Неиспользуемые строки пустые, числа равны нулю, `spawned=false`, `catalog=[]`.

```json
{
  "requestId": "run1-request1",
  "sessionId": "AW2038-everon",
  "mapId": "everon",
  "action": "INIT",
  "factionId": "US",
  "operationId": "",
  "eventId": "",
  "eventType": "",
  "targetId": "",
  "entryId": "",
  "prefab": "",
  "reservationId": "",
  "receiptId": "",
  "spawned": false,
  "quantity": 0,
  "catalog": []
}
```

Карты: `everon`, `arland`, `kolguyev`, `takistan`. Фракция игрока: `US`, `UK`, `AU`, `LOCAL_ALLIED`; пустое значение при первом `INIT` выбирает `US`. Существующая кампания не сбрасывается при повторном `INIT`. Для другой фракции нужен другой `sessionId`.

| action | Дополнительные поля и результат |
| --- | --- |
| `INIT` | Создать или восстановить кампанию. Сразу доступны четыре побочных задания. |
| `STATE`, `OPERATIONS`, `CATALOG` | Получить полный снимок: state, operations, catalog. |
| `SELECT_OPERATION` | `operationId`. Одновременно активна одна операция; проверяются сюжетные условия. |
| `WORLD_EVENT` | `operationId`, `eventId`, `eventType=OBJECTIVE_COMPLETED` или `OBJECTIVE_FAILED`. `targetId`, если указан, должен совпадать с ID операции. Размер награды берётся из шаблона на сервере. |
| `REGISTER_CATALOG` | `catalog` содержит до 32 проверенных native runtime записей. Максимум 256 записей в сессии. |
| `RESERVE_PURCHASE` | `entryId`, `quantity=1..20`. Списывает резерв снабжения, возвращает точный prefab и reservation ID. |
| `SETTLE_PURCHASE` | `reservationId`, `entryId`, `prefab`, `quantity`, `receiptId`, `spawned`. Все данные сверяются с резервом; `false` возвращает снабжение один раз. |

`REGISTER_CATALOG` принимает только эти поля записи:

```json
{"id":"US-rifleman","name":"Стрелок США","factionId":"US","category":"infantry","prefab":"{0123456789ABCDEF}Prefabs/Characters/Example.et"}
```

Это пример формата, не существующий ресурс. Перед регистрацией native runtime проверяет наличие конкретного ресурса. Bridge проверяет GUID/путь, разрешённую фракцию, категорию и уникальность ID. Изменить привязку зарегистрированного ID к другому префабу, категории или фракции нельзя. Поля `price`, `serverVerified`, награды и произвольные свойства HTTP-клиента отклоняются.

Категории и серверные цены снабжения: `infantry` 35; `cars` 100; `logistics` 140; `armor` 360; `artillery` 420; `mlrs` 500; `air_defence` 450; `static` 110; `helicopters` 600; `planes` 850; `uav` 300. Сюжетные ограничения категорий берутся из `campaign/campaign.js`. Каталог не моделирует ограниченный склад.

Ответ всегда содержит одинаковые поля:

```json
{
  "requestId":"run1-request1","ok":true,"errorCode":"","message":"",
  "state":{
    "sessionId":"AW2038-everon","mapId":"everon","factionId":"US",
    "phase":"hold","supplies":300,"awareness":15,"activeOperationId":"",
    "completedCount":0,"pendingPurchaseCount":0,"revision":1,
    "rank":"SERGEANT","service":"SOF","mapTitle":"...","lore":"..."
  },
  "operations":[{
    "id":"main-01","title":"Своя сторона рубежа","kind":"main",
    "description":"...","objectiveType":"rescue","targetId":"main-01",
    "reward":160,"available":true,"selected":false,
    "status":"available","availability":"available"
  }],
  "catalog":[{
    "id":"US-rifleman","name":"Стрелок США","category":"infantry",
    "factionId":"US","prefab":"{0123456789ABCDEF}Prefabs/Characters/Example.et",
    "cost":35,"available":true,"unlocked":true,"affordable":true
  }],
  "reservation":{"id":"","entryId":"","prefab":"","quantity":0,"cost":0,"status":""}
}
```

`operations` всегда содержит основную ветку и четыре незавершённых побочных задания. Поддерживаемые механики: `recon`, `clear`, `defend`, `rescue`. Первые побочные задания — `rescue_patrol`, `convoy_interdict`, `route_recon`, `outpost_defence`; успешное завершение побочного создаёт следующий экземпляр того же поддерживаемого типа. `description` содержит сюжетную цель, `objectiveType` выбирает конкретный исполнитель native runtime. Координаты выбираются и проверяются в игре. Неудачная операция не даёт награду и может быть выбрана повторно.

`reservation.status` равен `reserved`, `fulfilled` или `refunded`. В `INIT`/`STATE` возвращается пустой reservation: загрузка сохранения не повторяет спавн. Неопределённые покупки после обрыва связи остаются зарезервированными; `pendingPurchaseCount` показывает их число. Автоматического возврата или повторного спавна нет, поскольку мост не знает, успела ли игра создать сущности. Native runtime должен сохранять исходные request/reservation/receipt ID для безопасного повторения HTTP-запроса. Перед `spawned=false` он должен подтвердить отсутствие покупки либо удалить собственные частично созданные сущности.

## Сохранение и настройка native каталога

Сохранения лежат в `reforger/runtime/campaign-saves`. Карта и session ID хешируются вместе; пользовательские строки не становятся путями. Каждое изменение записывается во временный файл в той же папке, синхронизируется и атомарно заменяет снимок. Запросы одной сессии выполняются последовательно. Нельзя запускать несколько writer-процессов на одном каталоге сохранений.

```powershell
node reforger/bridge/server.js --campaign-state-dir "C:\GameData\AW2038" --coalition US,UK,AU,LOCAL_ALLIED,RHS_USAF
```

`--coalition` меняет допустимые фракции коалиции только при создании новой кампании; это настройка оператора, не HTTP-параметр. Для native модов список должен соответствовать настройке игрового runtime. Без параметра используется список коалиции из определения кампании. В коде доступны `createServer({campaignStorageDir, coalitionFactionIds, catalogProvider})` и `createCampaignService({storageDir, coalitionFactionIds, catalogProvider})`.

Опциональный `catalogProvider({mapId,sessionId})` при создании сессии возвращает проверенные сервером записи `campaign.buildPurchaseCatalog`: `id,title,factionId,category,prefab,price,available:true,serverVerified:true`. Непроверенные/отсутствующие записи исключаются. Вызов ограничен 5 секундами. По умолчанию каталог пуст и наполняется native `REGISTER_CATALOG`; выдуманных префабов нет.

Последние 32 изменяющих запроса сохраняют точный ответ и хеш тела для повторения после перезапуска. Другие данные с тем же request ID отклоняются. Дополнительно ID игровых событий, квитанций и заказов предотвращают повторное начисление/списание. При новой попытке операции нужны новые event ID. Читающие запросы возвращают актуальное состояние и не засоряют журнал повторов.

Ограничения: HTTP-тело 32 КиБ; 32 ожидающих запроса кампании; файл сохранения до 8 МБ; до 4096 игровых событий/операций и 2048 заказов в одной сессии. Повреждённое сохранение возвращает `SAVE_INVALID` и не перезаписывается пустой кампанией. Ошибка возвращает HTTP 4xx/5xx, `ok:false`, `errorCode`, пустые arrays и объект state с теми же полями. Browser Origin, не-JSON запросы и удалённые подключения отклоняются; CORS не включается.

Автономные тесты проверяют HTTP в mock-режиме, порядок сюжета, награды/возвраты, параллельные покупки, точность квитанций, ограничения каталога, повторение событий и восстановление сохранений. Проверка реальных условий целей и префабов остаётся в native runtime и проходит отдельно в игре.

