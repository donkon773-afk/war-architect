'use strict';
// Dedicated server settings: one schema drives the panel, the validation and
// the generated server.cfg / basic.cfg / difficulty profile / command lines.
// `target` says where a value ends up:
//   cfg     -> server.cfg            basic  -> basic.cfg (network tuning)
//   diff    -> class CustomDifficulty in <profile>.Arma3Profile
//   cli     -> arma3server_x64.exe command line
//   hc      -> headless client launch   launch -> process handling (priority, affinity)
// Every field has a plain-language `help`; the panel shows it next to the control.

const SECTIONS = [
  {id: 'main', title: 'Основное', hint: 'Имя сервера, пароли и число игроков.'},
  {id: 'client', title: 'Игра и администратор', hint: 'Запуск вашей игры вместе с сервером и права администратора без пароля.'},
  {id: 'hc', title: 'Headless-клиенты', hint: 'Отдельные процессы игры без картинки, которые считают ИИ вместо сервера.'},
  {id: 'perf', title: 'Производительность', hint: 'Как сервер использует процессор и память.'},
  {id: 'net', title: 'Сеть', hint: 'Сколько данных сервер отправляет игрокам. Менять, только если есть лаги или рассинхрон.'},
  {id: 'rules', title: 'Правила и защита', hint: 'Проверка файлов, BattlEye, голосования, выкидывание за пинг.'},
  {id: 'difficulty', title: 'Сложность', hint: 'Что видит и умеет игрок, насколько метко стреляет ИИ.'},
  {id: 'mission', title: 'Миссия и сохранение', hint: 'Как сервер запускает миссию и что делает, когда все вышли.'},
  {id: 'log', title: 'Журналы', hint: 'Что сервер пишет в файлы — нужно для поиска ошибок.'}
];

const F = (id, section, target, type, def, label, help, extra) => Object.assign({id, section, target, type, default: def, label, help}, extra || {});

const FIELDS = [
  // ---- main
  F('hostname', 'main', 'cfg', 'text', 'Architect War', 'Имя сервера', 'Так сервер называется в списке серверов.', {max: 120}),
  F('password', 'main', 'cfg', 'secret', '', 'Пароль для входа', 'Пусто — зайти может любой. Для игры с друзьями задайте пароль.', {max: 64}),
  F('passwordAdmin', 'main', 'cfg', 'secret', '', 'Пароль администратора', 'Нужен для команды #login в чате: даёт право менять миссию, выкидывать игроков. Не оставляйте пустым на открытом сервере.', {max: 64}),
  F('serverCommandPassword', 'main', 'cfg', 'secret', '', 'Пароль серверных команд', 'Нужен скриптам миссии, чтобы выполнять команды сервера (например, блокировать слоты). Обычно можно не трогать.', {max: 64}),
  F('maxPlayers', 'main', 'cfg', 'int', 16, 'Мест на сервере', 'Сколько человек может зайти одновременно. Каждый headless-клиент тоже занимает одно место — панель добавляет их сама.', {min: 1, max: 128}),
  F('port', 'main', 'cli', 'int', 2402, 'Порт', 'Сетевой порт сервера; он занимает ещё четыре следующих (до +4). Стандартный 2302 лучше не брать: его занимает сама игра или headless-клиент на этом же компьютере.', {min: 1024, max: 65000}),
  F('loopback', 'main', 'cfg', 'bool', false, 'Только локальная сеть', 'Сервер не показывается в интернете и не сообщает о себе в Steam. Включайте для игры на своём компьютере и по LAN.'),
  F('motd', 'main', 'cfg', 'lines', '', 'Приветствие', 'Строки, которые игрок видит в чате после входа. По одной на строку.', {max: 600}),
  F('motdInterval', 'main', 'cfg', 'int', 5, 'Пауза между строками приветствия, с', 'Через сколько секунд показывается следующая строка.', {min: 1, max: 60}),

  // ---- game client and admin (WarKit, 2026-12-12)
  F('clientLaunch', 'client', 'client', 'bool', true, 'Запускать игру вместе с сервером', 'После того как сервер откроет порт, панель запустит вашу Arma 3 с теми же модами, и игра сразу подключится к серверу (127.0.0.1, порт и пароль сервера).'),
  F('clientDelay', 'client', 'client', 'int', 15, 'Пауза перед запуском игры, с', 'Через сколько секунд после открытия порта сервером запускать игру. Если есть headless-клиенты, игра стартует после первого из них.', {min: 0, max: 600, showIf: {clientLaunch: true}}),
  F('clientName', 'client', 'client', 'text', '', 'Профиль игры', 'Имя профиля Arma 3, под которым зайти. Пусто — профиль по умолчанию.', {max: 60, showIf: {clientLaunch: true}}),
  F('clientWindowed', 'client', 'client', 'bool', false, 'В окне', 'Запустить игру в окне, а не на весь экран.', {showIf: {clientLaunch: true}}),
  F('adminUids', 'client', 'cfg', 'lines', '', 'Steam ID администраторов', 'По одному Steam ID (17 цифр) на строку. Этим игрокам команда #login в чате даёт права администратора без пароля. Зевс (клавиша Y) в миссиях WarKit есть у игроков по параметру «Зевс у игроков». Свой Steam ID видно в профиле Steam (ссылка вида steamcommunity.com/profiles/7656…).', {max: 800}),

  // ---- headless clients
  F('hcCount', 'hc', 'hc', 'int', 0, 'Сколько headless-клиентов', '0 — весь ИИ считает сам сервер. 1–5 — столько отдельных процессов возьмут ИИ на себя, и сервер будет держать больше кадров. Каждый клиент — это ещё одна копия игры в памяти (2–4 ГБ) и одно ядро процессора.', {min: 0, max: 5}),
  F('hcDelay', 'hc', 'hc', 'int', 20, 'Пауза между запусками, с', 'Клиенты запускаются по очереди, чтобы не грузить диск все разом. 20 секунд — проверенное значение из A3 Оптимизатора.', {min: 3, max: 120}),
  F('hcWaitServer', 'hc', 'hc', 'int', 30, 'Пауза после старта сервера, с', 'Через сколько секунд после того, как сервер открыл порт, запускать первого клиента.', {min: 5, max: 600}),
  F('hcAffinity', 'hc', 'launch', 'bool', true, 'Развести по ядрам', 'Каждый клиент получает своё ядро процессора, сервер — два ядра, остальное остаётся вашей игре. Раскладка та же, что в A3 Оптимизаторе. На процессоре меньше чем с 4 ядрами не применяется.'),
  F('hcPriority', 'hc', 'launch', 'choice', 'AboveNormal', 'Приоритет клиентов', 'Насколько Windows отдаёт процессор клиентам раньше других программ.', {options: [['Normal', 'Обычный'], ['AboveNormal', 'Выше обычного'], ['High', 'Высокий']]}),
  F('hcLocalOnly', 'hc', 'cfg', 'bool', true, 'Пускать клиентов только с этого компьютера', 'Сервер принимает headless-клиентов только с адреса 127.0.0.1. Выключите и впишите адреса ниже, если клиент работает на другом компьютере (например, на ноутбуке).'),
  F('hcExtraIps', 'hc', 'cfg', 'lines', '', 'Адреса удалённых клиентов', 'IP-адреса других компьютеров с headless-клиентами, по одному на строку.', {max: 400, showIf: {hcLocalOnly: false}}),

  // ---- performance
  F('serverPriority', 'perf', 'launch', 'choice', 'High', 'Приоритет сервера', 'Насколько Windows отдаёт процессор серверу раньше других программ. «Высокий» — обычный выбор для игрового сервера.', {options: [['Normal', 'Обычный'], ['AboveNormal', 'Выше обычного'], ['High', 'Высокий']]}),
  F('cpuCount', 'perf', 'cli', 'int', 0, 'Ядер для сервера', '0 — игра решает сама. Число — сколько ядер разрешено занять.', {min: 0, max: 64}),
  F('exThreads', 'perf', 'cli', 'choice', '7', 'Дополнительные потоки', 'Вынести загрузку файлов и геометрии в отдельные потоки. «Все» подходит процессорам от 4 ядер.', {options: [['0', 'Нет'], ['3', 'Только файлы'], ['7', 'Все']]}),
  F('enableHT', 'perf', 'cli', 'bool', true, 'Использовать логические ядра', 'Разрешить игре занимать и «половинки» ядер (Hyper-Threading / SMT).'),
  F('hugePages', 'perf', 'cli', 'bool', true, 'Большие страницы памяти', 'Немного ускоряет работу с памятью. Требует право Windows «Блокировка страниц в памяти»; без него сервер просто проигнорирует настройку.'),
  F('malloc', 'perf', 'cli', 'choice', '', 'Распределитель памяти', 'Какая библиотека выдаёт игре память. «Стандартный» — безопасный выбор.', {options: [['', 'Стандартный'], ['system', 'Системный Windows'], ['mimalloc_v212', 'mimalloc']]}),
  F('maxMem', 'perf', 'cli', 'int', 0, 'Предел памяти, МБ', '0 — без предела. Задайте, если серверу нельзя занимать всю память компьютера.', {min: 0, max: 131072}),
  F('limitFPS', 'perf', 'cli', 'int', 50, 'Потолок кадров сервера', 'Сервер не будет считать больше стольких кадров в секунду. 50 — стандарт; выше смысла мало, только греет процессор.', {min: 10, max: 1000}),
  F('loadMissionToMemory', 'perf', 'cli', 'bool', true, 'Держать миссию в памяти', 'Миссия читается с диска один раз — новые игроки подключаются быстрее.'),
  F('viewDistanceServer', 'perf', 'diff', 'int', 3000, 'Дальность обзора сервера, м', 'На каком расстоянии сервер и ИИ «видят» мир. Больше — ИИ замечает дальше, но сервер считает медленнее.', {min: 500, max: 12000}),

  // ---- network (basic.cfg)
  F('MaxMsgSend', 'net', 'basic', 'int', 256, 'Пакетов за кадр', 'Сколько сетевых пакетов сервер отправляет за один свой кадр. Больше — плавнее при многих игроках, но выше нагрузка на сеть.', {min: 64, max: 4096}),
  F('MaxSizeGuaranteed', 'net', 'basic', 'int', 512, 'Размер важного пакета, байт', 'Пакеты, которые обязаны дойти (выстрелы, смерть, посадка в технику).', {min: 128, max: 1300}),
  F('MaxSizeNonguaranteed', 'net', 'basic', 'int', 256, 'Размер обычного пакета, байт', 'Пакеты с положением техники и людей. Меньше — чаще обновления, плавнее движение.', {min: 64, max: 1300}),
  F('MinBandwidth', 'net', 'basic', 'int', 131072, 'Гарантированный канал, бит/с', 'Скорость, на которую сервер рассчитывает всегда.', {min: 16384, max: 1073741824}),
  F('MaxBandwidth', 'net', 'basic', 'int', 10000000000, 'Предел канала, бит/с', 'Больше этого сервер отправлять не станет. Для локальной игры оставьте огромным.', {min: 131072, max: 100000000000}),
  F('MinErrorToSend', 'net', 'basic', 'float', 0.001, 'Точность дальних объектов', 'Насколько должен сдвинуться далёкий объект, чтобы сервер сообщил об этом. Меньше — точнее, но больше трафика.', {min: 0.0001, max: 1}),
  F('MinErrorToSendNear', 'net', 'basic', 'float', 0.01, 'Точность ближних объектов', 'То же для объектов рядом с игроком.', {min: 0.0001, max: 1}),
  F('MaxCustomFileSize', 'net', 'basic', 'int', 0, 'Свои эмблемы и лица, байт', '0 — запретить игрокам загружать свои картинки и звуки (экономит трафик).', {min: 0, max: 1600000}),
  F('maxPacketSize', 'net', 'basic', 'int', 1400, 'Предел размера пакета, байт', 'Уменьшайте до 1300, только если игроков через VPN выкидывает.', {min: 600, max: 1444}),

  // ---- rules
  F('battlEye', 'rules', 'cfg', 'bool', false, 'BattlEye', 'Античит. Для своей игры с локальными модами обычно выключен: неподписанные моды он не пускает.'),
  F('verifySignatures', 'rules', 'cfg', 'choice', '0', 'Проверка модов игроков', 'Сравнивать ли файлы модов игрока с сервером. Для игры с друзьями на одинаковых модах — «Не проверять».', {options: [['0', 'Не проверять'], ['2', 'Проверять подписи']]}),
  F('allowedFilePatching', 'rules', 'cfg', 'choice', '1', 'Разрешить изменённые файлы', 'Нужно headless-клиентам и модам, которые читают файлы с диска.', {options: [['0', 'Никому'], ['1', 'Только headless-клиентам'], ['2', 'Всем']]}),
  F('kickDuplicate', 'rules', 'cfg', 'bool', true, 'Не пускать двойников', 'Выкидывать второго игрока с тем же идентификатором.'),
  F('voteThreshold', 'rules', 'cfg', 'float', 0.33, 'Доля голосов', 'Какая часть игроков должна проголосовать, чтобы решение прошло. 0.33 — треть.', {min: 0, max: 1.5}),
  F('voteMissionPlayers', 'rules', 'cfg', 'int', 1, 'Игроков для выбора миссии', 'При скольких игроках начинается голосование за миссию.', {min: 1, max: 64}),
  F('disableVoN', 'rules', 'cfg', 'bool', false, 'Выключить голосовую связь', 'Включайте, если играете с TFAR/ACRE или говорите в Discord.'),
  F('vonCodecQuality', 'rules', 'cfg', 'int', 10, 'Качество голоса', '1 — хуже, 30 — лучше. 10 достаточно для разборчивой речи.', {min: 1, max: 30}),
  F('persistent', 'rules', 'cfg', 'bool', true, 'Миссия живёт без игроков', 'Сервер продолжает миссию, когда все вышли. Выключено — миссия закончится.'),
  F('drawingInMap', 'rules', 'cfg', 'bool', true, 'Рисование на карте', 'Разрешить игрокам рисовать линии на карте.'),
  F('maxPing', 'rules', 'cfg', 'int', 0, 'Выкидывать за пинг выше, мс', '0 — не выкидывать.', {min: 0, max: 2000}),
  F('maxDesync', 'rules', 'cfg', 'int', 0, 'Выкидывать за рассинхрон выше', '0 — не выкидывать.', {min: 0, max: 5000}),
  F('maxPacketLoss', 'rules', 'cfg', 'int', 0, 'Выкидывать за потерю пакетов выше, %', '0 — не выкидывать.', {min: 0, max: 100}),
  F('disconnectTimeout', 'rules', 'cfg', 'int', 90, 'Ждать пропавшего игрока, с', 'Сколько секунд держать место за игроком, у которого пропала связь.', {min: 5, max: 600}),
  F('steamProtocolMaxDataSize', 'rules', 'cfg', 'int', 8192, 'Место под список модов, байт', 'При большом наборе модов сервер пропадает из списка, если этого числа не хватает. 8192 хватает почти всегда.', {min: 1024, max: 16384}),

  // ---- difficulty
  F('forcedDifficulty', 'difficulty', 'cfg', 'choice', 'Custom', 'Уровень сложности', '«Свой» — действуют настройки ниже. Остальные — готовые наборы игры.', {options: [['Recruit', 'Новобранец'], ['Regular', 'Обычный'], ['Veteran', 'Ветеран'], ['Custom', 'Свой']]}),
  F('aiSkill', 'difficulty', 'diff', 'float', 0.6, 'Умение ИИ', 'Насколько быстро ИИ замечает, обходит, реагирует. 0 — новичок, 1 — эксперт.', {min: 0, max: 1, step: 0.05}),
  F('aiPrecision', 'difficulty', 'diff', 'float', 0.4, 'Меткость ИИ', 'Насколько точно ИИ стреляет. 0.3–0.45 — играбельно, выше 0.6 — снайперы.', {min: 0, max: 1, step: 0.05}),
  F('reducedDamage', 'difficulty', 'diff', 'bool', false, 'Пониженный урон игроку', 'Игрок выдерживает больше попаданий.'),
  F('groupIndicators', 'difficulty', 'diff', 'choice', '1', 'Метки своего отряда', 'Значки над бойцами своего отряда.', {options: [['0', 'Нет'], ['1', 'Вблизи'], ['2', 'Всегда']]}),
  F('friendlyTags', 'difficulty', 'diff', 'choice', '1', 'Имена своих', 'Подписи над союзниками.', {options: [['0', 'Нет'], ['1', 'Вблизи'], ['2', 'Всегда']]}),
  F('enemyTags', 'difficulty', 'diff', 'choice', '0', 'Имена противников', 'Подписи над врагами. Обычно выключено.', {options: [['0', 'Нет'], ['1', 'Вблизи'], ['2', 'Всегда']]}),
  F('detectedMines', 'difficulty', 'diff', 'choice', '1', 'Метки найденных мин', 'Показывать треугольники над обнаруженными минами.', {options: [['0', 'Нет'], ['1', 'Вблизи'], ['2', 'Всегда']]}),
  F('commands', 'difficulty', 'diff', 'choice', '1', 'Значки приказов', 'Метки точек движения и целей.', {options: [['0', 'Нет'], ['1', 'Затухающие'], ['2', 'Всегда']]}),
  F('waypoints', 'difficulty', 'diff', 'choice', '1', 'Метки маршрута', 'Показывать точку маршрута в мире.', {options: [['0', 'Нет'], ['1', 'Затухающие'], ['2', 'Всегда']]}),
  F('weaponInfo', 'difficulty', 'diff', 'choice', '2', 'Сведения об оружии', 'Патроны и режим огня в углу экрана.', {options: [['0', 'Нет'], ['1', 'Затухающие'], ['2', 'Всегда']]}),
  F('stanceIndicator', 'difficulty', 'diff', 'choice', '2', 'Значок стойки', 'Показывает, стоит боец, сидит или лежит.', {options: [['0', 'Нет'], ['1', 'Затухающий'], ['2', 'Всегда']]}),
  F('staminaBar', 'difficulty', 'diff', 'bool', true, 'Полоса выносливости', 'Показывать запас сил.'),
  F('weaponCrosshair', 'difficulty', 'diff', 'bool', false, 'Перекрестие', 'Прицел в центре экрана без прицеливания.'),
  F('visionAid', 'difficulty', 'diff', 'bool', false, 'Подсветка целей', 'Игра выделяет замеченных врагов. Сильно упрощает бой.'),
  F('thirdPersonView', 'difficulty', 'diff', 'choice', '1', 'Вид от третьего лица', 'Разрешить камеру из-за спины.', {options: [['0', 'Запретить'], ['1', 'Разрешить'], ['2', 'Только в технике']]}),
  F('cameraShake', 'difficulty', 'diff', 'bool', true, 'Тряска камеры', 'Камера дрожит от взрывов и стрельбы.'),
  F('scoreTable', 'difficulty', 'diff', 'bool', true, 'Таблица счёта', 'Показывать список игроков с убийствами.'),
  F('deathMessages', 'difficulty', 'diff', 'bool', true, 'Сообщения о гибели', 'Писать в чат, кто кого убил.'),
  F('vonID', 'difficulty', 'diff', 'bool', true, 'Кто говорит', 'Показывать имя говорящего по голосовой связи.'),
  F('mapContent', 'difficulty', 'diff', 'bool', false, 'Игрок и союзники на карте', 'Показывать на карте себя и своих без GPS. Удобно, но нереалистично.'),
  F('mapContentEnemy', 'difficulty', 'diff', 'bool', false, 'Замеченные враги на карте', 'Автоматически ставить метки замеченных врагов.'),
  F('mapContentMines', 'difficulty', 'diff', 'bool', true, 'Найденные мины на карте', 'Отмечать обнаруженные мины на карте.'),
  F('autoReport', 'difficulty', 'diff', 'bool', false, 'Автодоклад о целях', 'Боец сам сообщает отряду о замеченном враге.'),
  F('multipleSaves', 'difficulty', 'diff', 'bool', false, 'Несколько сохранений', 'Только для одиночных миссий; на сервере обычно не нужно.'),
  F('tacticalPing', 'difficulty', 'diff', 'choice', '1', 'Тактическая метка', 'Игрок может коротко указать точку отряду.', {options: [['0', 'Запретить'], ['1', 'В мире'], ['2', 'На карте'], ['3', 'Везде']]}),

  // ---- mission
  F('autoInit', 'mission', 'cli', 'bool', true, 'Запускать миссию сразу', 'Сервер стартует миссию сам, не дожидаясь первого игрока. Нужно, чтобы headless-клиенты подключились заранее. Работает вместе с «Миссия живёт без игроков».'),
  F('missionDifficulty', 'mission', 'cfg', 'choice', 'Custom', 'Сложность миссии', 'С какой сложностью запускается выбранная миссия.', {options: [['Recruit', 'Новобранец'], ['Regular', 'Обычный'], ['Veteran', 'Ветеран'], ['Custom', 'Своя']]}),
  F('skipLobby', 'mission', 'cfg', 'bool', false, 'Пропускать выбор слотов', 'Игрок сразу попадает в игру на свободное место.'),
  F('autoSelectMission', 'mission', 'cfg', 'bool', true, 'Сама выбирать миссию', 'Сервер не ждёт, пока администратор выберет миссию.'),
  F('randomMissionOrder', 'mission', 'cfg', 'bool', false, 'Случайный порядок миссий', 'Имеет смысл, если в списке больше одной миссии.'),
  F('missionsToServerRestart', 'mission', 'cfg', 'int', 0, 'Перезапуск после миссий', 'После скольких миссий сервер перезапустится. 0 — никогда.', {min: 0, max: 50}),
  F('roleTimeOut', 'mission', 'cfg', 'int', 90, 'Время на выбор слота, с', '0 — без ограничения.', {min: 0, max: 600}),
  F('briefingTimeOut', 'mission', 'cfg', 'int', 60, 'Время на брифинг, с', '0 — без ограничения.', {min: 0, max: 600}),
  F('debriefingTimeOut', 'mission', 'cfg', 'int', 45, 'Время на итоги, с', '0 — без ограничения.', {min: 0, max: 600}),
  F('lobbyIdleTimeout', 'mission', 'cfg', 'int', 0, 'Выкидывать из лобби через, с', '0 — не выкидывать тех, кто долго стоит в выборе слотов.', {min: 0, max: 3600}),

  // ---- logs
  F('logFile', 'log', 'cfg', 'text', 'server_console.log', 'Файл консоли', 'Сюда сервер пишет то же, что в своё окно.', {max: 80}),
  F('timeStampFormat', 'log', 'cfg', 'choice', 'short', 'Время в журнале', 'Ставить ли время перед каждой строкой.', {options: [['none', 'Нет'], ['short', 'Короткое'], ['full', 'Полное']]}),
  F('netlog', 'log', 'cli', 'bool', false, 'Журнал сети', 'Подробная запись сетевого обмена. Очень большой файл — включать только для поиска сетевой ошибки.'),
  F('statisticsEnabled', 'log', 'cfg', 'bool', false, 'Отправлять статистику разработчикам', 'Анонимные данные о работе сервера для Bohemia Interactive.')
];

const BY_ID = new Map(FIELDS.map(field => [field.id, field]));

function defaults() {
  const out = {};
  for (const field of FIELDS) out[field.id] = field.default;
  return out;
}

function coerce(field, raw) {
  switch (field.type) {
    case 'bool': return raw === true || raw === 'true' || raw === 1 || raw === '1';
    case 'int': case 'float': {
      let value = Number(raw);
      if (!Number.isFinite(value)) value = field.default;
      if (field.type === 'int') value = Math.round(value);
      if (field.min !== undefined) value = Math.max(field.min, value);
      if (field.max !== undefined) value = Math.min(field.max, value);
      return value;
    }
    case 'choice': {
      const value = String(raw === undefined || raw === null ? '' : raw);
      return field.options.some(option => option[0] === value) ? value : field.default;
    }
    default: {
      // Text ends up inside quoted config strings: drop control characters
      // (keeping newlines for multi-line fields) and cap the length.
      let value = String(raw === undefined || raw === null ? '' : raw).replace(/\r/g, '');
      value = field.type === 'lines' ? value.replace(/[\u0000-\u0009\u000b-\u001f]/g, '') : value.replace(/[\u0000-\u001f]/g, '');
      return value.slice(0, field.max || 200);
    }
  }
}

// Returns a complete, clean settings object: unknown keys dropped, every known
// key present, numbers clamped. Safe to call on anything read from disk or the UI.
function normalize(input) {
  const source = input && typeof input === 'object' ? input : {};
  const out = {};
  for (const field of FIELDS) out[field.id] = coerce(field, Object.prototype.hasOwnProperty.call(source, field.id) ? source[field.id] : field.default);
  return out;
}

const api = {SECTIONS, FIELDS, BY_ID, defaults, normalize};
if (typeof module !== 'undefined' && module.exports) module.exports = api;
if (typeof window !== 'undefined') window.DedicatedSettings = api;
