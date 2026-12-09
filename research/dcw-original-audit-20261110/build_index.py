from pathlib import Path
import collections
import hashlib
import json
import re

ROOT = Path(__file__).resolve().parent
SOURCE = ROOT / 'source'
manifest = json.loads((ROOT / 'manifest.json').read_text(encoding='utf-8'))
parsing = json.loads((ROOT / 'parse-results.json').read_text(encoding='utf-8'))
parse_map = {row['path'].casefold(): row['passed'] for row in parsing['files']}
files = {row['path'].casefold(): row for row in manifest['files']}


def strip_comments(text):
    # Preserve strings (including quoted action code), line numbers and offsets.
    token = r'"(?:""|[^"\n])*"|\'(?:\'\'|[^\'\n])*\'|/\*[\s\S]*?\*/|//[^\n]*'
    return re.sub(token, lambda m: re.sub(r'[^\n]', ' ', m[0]) if m[0].startswith(('//', '/*')) else m[0], text)


texts = {}
for key, row in files.items():
    path = SOURCE / row['path']
    if path.suffix.lower() in {'.sqf', '.hpp', '.ext', '.bikb', '.xml'}:
        texts[key] = path.read_text(encoding='utf-8-sig')

cfg = strip_comments(texts['dcw/functions/cfgfunctions.hpp'])
registered = {}
for block in re.finditer(r'file\s*=\s*"([^"]+)";([\s\S]*?)(?=\n\s*};)', cfg):
    directory = block[1].replace('\\', '/')
    for function in re.finditer(r'class\s+(\w+)\s*\{\s*\};', block[2]):
        symbol = 'DCW_fnc_' + function[1]
        path = directory + '/fn_' + function[1] + '.sqf'
        registered[symbol.casefold()] = {'symbol': symbol, 'path': files.get(path.casefold(), {}).get('path', path), 'kind': 'CfgFunctions'}

definitions = collections.defaultdict(list)
for name, data in registered.items():
    definitions[name].append(data)
references = collections.defaultdict(list)
for path, raw in texts.items():
    if Path(path).suffix.lower() not in {'.sqf', '.hpp', '.ext', '.bikb'}:
        continue
    code = strip_comments(raw)
    for match in re.finditer(r'\b(DCW_fnc_\w+)\s*=(?!=)', code, flags=re.I):
        definitions[match[1].casefold()].append({'symbol': match[1], 'path': files[path]['path'], 'line': code[:match.start()].count('\n') + 1, 'kind': 'assignment'})
    for match in re.finditer(r'\bDCW_fnc_\w+\b', code, flags=re.I):
        references[match[0].casefold()].append({'symbol': match[0], 'path': files[path]['path'], 'line': code[:match.start()].count('\n') + 1})

unresolved = {name: refs for name, refs in references.items() if name not in definitions}
unregistered = [row['path'] for row in files.values() if row['path'].lower().startswith('dcw/functions/') and row['path'].lower().endswith('.sqf') and row['path'].casefold() not in {x['path'].casefold() for x in registered.values()}]
groups = collections.Counter()
for row in files.values():
    p = Path(row['path'])
    group = '/'.join(p.parts[:3]) if len(p.parts) > 3 and p.parts[1] == 'functions' else '/'.join(p.parts[:-1]) or '(root)'
    groups[group] += 1

description_lines = '''
actionCamp|Действия лагеря игрока: отдых, перемещение и работа с базой.
addCivilianAction|Действия и разговоры с гражданскими.
addTorch|Факел/освещение для персонажа.
badGuyLoadout|Особое снаряжение враждебного персонажа.
camp|Создание и обслуживание полевого лагеря.
localChief|Староста поселения: сведения, помощь, укрепление и политические действия.
medic|Платное лечение у медика.
mortarbombing|Миномётный обстрел района игрока.
addActionFunctions|Регистрация функций действий NPC, инструкторов, советников и снабжения.
randomAnimation|Случайные фоновые анимации.
shout|Реплика/реакция персонажа.
surrender|Сдача противника.
updateRep|Изменение местной поддержки по игровым событиям.
camFollow|Следование камеры за объектом.
compoundSecuredCutScene|Кат-сцена укрепления поселения.
factionClasses|Получение/подготовка классов фракций.
factionGetUnits|Отбор классов фракции по наследованию и фильтрам имён.
factionList|Список доступных фракций заданной стороны.
factionGetSupportUnits|Отбор подходящей техники поддержки и внешней подвески.
getConfigVehicles|Сканирование доступных классов CfgVehicles.
getCompoundStateLabel|Подписи состояний поселения.
getClusters|Построение кластеров населённых пунктов и зданий.
isInMarker|Проверка попадания позиции в область маркера.
findBuildings|Поиск подходящих зданий и внутренних позиций.
addMarker|Создание маркера населённого пункта.
deleteMarker|Удаление маркера.
findNearestMarker|Поиск ближайшей подходящей записи поселения.
cachePut|Удаление далёких объектов с сохранением численности по категориям.
showIndicator|Краткий индикатор района/поддержки на экране.
talk|Очередь реплик, субтитры и обработчик пробела.
getVisibility|Проверка видимости объекта.
undercover|Маскировка игрока под противника и обнаружение обмана.
setCompoundState|Изменение политического состояния поселения.
setCompoundSupport|Изменение поддержки от 0 до 100.
surrenderSystem|Система захвата/сдачи игрока.
captured|Сцена плена и попытка побега.
getMarkerById|Поиск записи MARKERS по идентификатору.
refreshMarkerStats|Пересчёт живых объектов и численности района.
teleport|Перемещение группы.
addAction|Обёртка добавления действия.
removeAction|Обёртка удаления действия.
allPlayers|Игроки без сущностей headless client.
fillClusters|Заполнение кластеров состоянием, населением, задачами и поддержкой.
conversation|Вспомогательная система диалогов.
showSubtitle|Показ субтитров.
hideSubtitle|Скрытие субтитров.
respawn|Правила смерти/ранения, возвращение в лагерь и лимит жизней.
respawnDialog|Экран выбора возрождения.
spawnUnits|Создание юнитов и первичная настройка.
spawnAsEnemy|Настройка/создание замаскированного вражеского персонажа.
spawnChaser|Создание преследователей игрока.
spawnOutpost|Вражеский пост и действие его захвата.
spawnMeetingPoint|Место встреч жителей.
spawnCivil|Гражданское население поселения.
spawnEnemy|Вражеское население/гарнизон поселения.
spawnAircraft|Фоновая гражданская авиация у аэродромов.
spawnFriendlyOutpost|Союзный пост.
spawnMortar|Миномётная позиция.
spawnCars|Машины внутри поселений.
spawnMainObjective|Командир, охрана, переходы между лагерями и условие победы.
spawnSecondaryObjective|Офицеры и переход к конвою.
spawnConvoy|Колонна противника с командиром/разведданными.
spawnPosition|Подбор позиции юнита у зданий/в здании.
spawnCrashSite|Место крушения и задача поиска.
spawnDefendTask|Нападение на населённый пункт и задача обороны.
spawnIED|Импровизированные взрывные устройства.
spawnFriendly|Союзники/местное сопротивление в поселении.
spawnCrate|Состав виртуального арсенала ящика.
spawnHumanitaryOutpost|Гуманитарный пост.
spawnObjects|Размещение композиции объектов.
spawnHumanitar|Персонал гуманитарного поселения.
spawnSnipers|Снайперская группа и задача её уничтожения.
spawnSheep|Пастухи и стада.
spawnRandomEnemies|Фоновые патрули противника/союзников.
spawnRandomCivilian|Фоновые гражданские вне поселений.
spawnRandomCar|Фоновый дорожный транспорт.
spawnChopper|Вражеский вертолётный патруль.
spawnLoop|Активация/кэширование поселений и проверка зачистки.
spawnTank|Бронетехника противника и связанное задание.
enemyCompoundPatrol|Поведение гарнизона поселения.
civilianCompoundPatrol|Поведение жителей поселения.
simplePatrol|Короткий патруль вокруг позиции.
largePatrol|Патруль большого района.
chase|Преследование замеченного игрока.
aircraftPatrol|Маршрут фонового самолёта.
carPatrol|Маршрут автомобиля.
officerPatrol|Поездки офицера и изменение состояния населённых пунктов.
civilianPatrol|Гражданское движение и реакции.
goToMeeting|Движение к месту встречи.
chopperPatrol|Маршрут вертолёта.
humanitarPatrol|Поведение гуманитарного персонала.
patrolDistributeToHC|Передача групп вычислительному headless client на выделенном сервере.
getIntel|Получение сведений о локальных побочных задачах.
cache|Склад оружия как побочная задача.
hostage|Заложник и освобождение через удерживаемое действие.
success|Завершение задачи, награда и изменение поддержки.
failed|Провал и удаление задачи.
createTask|Создание задачи с типом, описанием и наградами.
mainObjectiveIntel|Сведения о прежнем лагере главного командира.
compoundSecured|Действия после укрепления поселения.
foundCommander|Следы лагеря: направление и примерная дистанция до командира; регистрации нет.
HandleFiredNear|Реакция на близкие выстрелы.
HandleDamaged|Реакция на повреждение.
HandleKill|Учёт гибели и наград/штрафов.
HandleAttacked|Реакция на нападение.
SupportInit|Провайдеры стандартной поддержки Arma и запросчик поддержки.
addSupportUi|Доступ к меню поддержки.
UpdateScore|Общий счёт очков группы.
Afford|Проверка цены и запрос списания очков.
displaySupportUiDialog|Заполнение и открытие окна поддержки.
DisplayScore|Экранное отображение очков.
GetCrateItems|Сбор доступного снаряжения из юнитов фракции.
BuildingKit|Строительный контейнер и действия.
TriggerSupport|Покупка/вызов выбранного вида поддержки.
vehicleLift|Доставка транспорта/ящика вертолётом на внешней подвеске.
crateLift|Отдельная старая доставка ящика; регистрации нет.
medicalInit|Инициализация медицинских обработчиков AI; основной цикл MEDEVAC закомментирован.
spawnHelo|Создание медицинского вертолёта для старой ветки MEDEVAC.
spawnHeloCrew|Экипаж медицинского вертолёта.
spawnHeloReplacement|Замена медицинского вертолёта.
HandleDamage|Перехват повреждений и переход в ранение.
HandleKilled|Медицинская обработка смерти.
heal|Лечение раненого.
carry|Перетаскивание раненого.
chopperpath|Построение маршрута медицинского вертолёта.
calculateTimeToHeal|Расчёт времени лечения.
spawnHealEquipement|Медицинское оснащение/объекты.
spawnObject|Вспомогательное создание медицинского объекта.
dropInHelo|Погрузка раненого в вертолёт.
help|Поиск и назначение помощи раненому.
removeFAKS|Удаление аптечек по правилам медицинской подсистемы.
deleteMedevac|Удаление объектов старой эвакуации.
caller|Вспомогательный вызов медицинской помощи.
FirstAid|Первая помощь.
injured|Состояние ранения, анимация, помощь и действия.
removeActionHeal|Удаление действия лечения.
addActionHeal|Добавление лечения и переноски.
resetState|Сброс состояния и настройка персонажа.
resetStateAI|Настройка медицинских обработчиков AI.
abortMedevac|Прерывание старой медицинской эвакуации; регистрации нет.
save|Старый медицинский файл сохранения; не регистрация одноимённой функции стартового окна.
buildingDialog|Окно выбора объектов строительства.
affordObject|Покупка строительного объекта.
grabObject|Поднять и перемещать объект.
placeObject|Размещение строительного объекта.
sellObject|Продажа строительного объекта с возвратом части цены.
addActionObject|Действия перемещения/продажи построенного объекта.
recruitDialog|Окно найма охраны.
getUnitCost|Цена юнита по стоимости его класса.
affordRecruit|Оплата, создание и назначение охранного патруля.
findSafePos|Незарегистрированная обёртка поиска позиции.
'''
purposes = dict(line.split('|', 1) for line in description_lines.strip().splitlines())
purposes = {k.casefold(): v for k, v in purposes.items()}
special = {
    'init.sqf': 'Корневая точка входа, запускает DCW/init.sqf.',
    'description.ext': 'Корневая конфигурация миссии; включает DCW/includes.hpp.',
    'mission.sqm': 'Бинарная Eden-сцена: игроки, HC, база и параметры сценария; декодирована отдельно.',
    'stringtable.xml': '245 ключей локализации, 7 языковых полей на ключ.',
    'DCW/init.sqf': 'Общая инициализация, компиляция UI, конфигурация, разделение server/client/HC.',
    'DCW/client.sqf': 'Клиентские настройки, стартовое окно, брифинг, интерфейс, IED и возрождение.',
    'DCW/server.sqf': 'Серверный запуск мира, лагеря, NPC, целей и фоновых циклов.',
    'DCW/headlessClient.sqf': 'Инициализация вычислительного headless client.',
    'DCW/variables.sqf': 'Начальные глобальные переменные и публикация состояния.',
    'DCW/includes.hpp': 'Общие параметры, подключение функций, окон, музыки, озвучки и очистки.',
    'DCW/config/config-default.sqf': 'Активные исходные классы, лимиты, цены, строительный каталог и события.',
    'DCW/config/ace-config.sqf': 'Настройки интеграции ACE старого образца.',
    'DCW/config/config-dialog.sqf': 'Открытие стартового окна, наполнение списков и камера.',
    'DCW/config/config-dialog-functions.sqf': 'Обработчики выбора фракций, сохранение параметров, переключение юнитов и арсенал.',
    'DCW/config/MissionSetup.sqf': 'Серверное применение параметров и формирование пулов классов.',
    'DCW/intro/intro.sqf': 'Активное вступление перед началом игры.',
    'DCW/functions/CfgFunctions.hpp': 'Регистрация 146 функций из файлов через CfgFunctions.',
}


def purpose(row):
    path = row['path']
    if path in special:
        return special[path]
    p = Path(path)
    if '/legacy/' in path:
        return 'Архивная конфигурация классов для старой карты/набора модов; текущая цепочка запуска её не подключает.' if '/config/' in path else 'Архивная вступительная сцена другой карты; текущая цепочка запуска её не подключает.'
    if '/composition/' in path:
        return 'Данные композиции: классы объектов, относительные позиции и ориентация.'
    if '/loadout/' in path:
        return 'Предустановленное снаряжение роли: ' + p.stem.replace('loadout-', '') + '.'
    if p.stem.lower().startswith('fn_'):
        name = re.sub(r' copy(?: \d+)?$', '', p.stem[3:], flags=re.I).casefold()
        return purposes.get(name, 'Функция сценария; см. исходник и карту ссылок.') + (' Точная резервная копия основного файла.' if ' copy' in p.stem.lower() else '')
    if p.suffix.lower() == '.hpp':
        return 'Конфигурация интерфейса/ресурсов: ' + p.stem + '.'
    if p.suffix.lower() in {'.bikb', '.lip'}:
        return 'Определения реплик/синхронизация губ для системы диалогов.'
    if p.suffix.lower() in {'.ogg', '.wss', '.wav'}:
        return 'Звуковой ресурс.'
    if p.suffix.lower() in {'.jpg', '.paa'}:
        return 'Изображение интерфейса, загрузки или задания.'
    return 'Ресурс сценария.'

special['DCW/functions/CfgFunctions.hpp'] = f'Регистрация {len(registered)} функций из файлов через CfgFunctions.'
symbols_by_file = collections.defaultdict(list)
for symbol, defs in definitions.items():
    for data in defs:
        symbols_by_file[data['path'].casefold()].append(data['symbol'])

index = [
    '# Указатель всех файлов Dynamic Civil War Malden 0.9.3', '',
    'Проверена установленная русифицированная копия. Порядок — по путям внутри оригинального PBO. Файлы в `source` не изменялись.', '',
    f"Всего файлов: **{len(files)}**; SQF: **{parsing['sqfCount']}**; регистраций CfgFunctions: **{len(registered)}**. Синтаксический разбор: {parsing['passed']} SQF без ошибок, {parsing['sqfCount'] - parsing['passed']} с ошибками. Это не исполнение в Arma.", '',
    '«Зарегистрирована» означает наличие в CfgFunctions, а не доказанный вызов во время игры. «Определения» могут находиться в неактивной ветке. Карта ссылок учитывает имена внутри строк действий/remoteExec; она не доказывает достижимость и не заменяет граф исполнения.', '',
    '| Файл | Строк / байт | Роль | Подключение / синтаксис |',
    '|---|---:|---|---|',
]
for key in sorted(files):
    row = files[key]
    path = row['path']
    flags = []
    if key in parse_map:
        flags.append('SQF: OK' if parse_map[key] else '**SQF: ОШИБКА**')
    if key in {d['path'].casefold() for d in registered.values()}:
        flags.append('CfgFunctions')
    elif key in {p.casefold() for p in unregistered}:
        flags.append('нет регистрации CfgFunctions')
    if '/legacy/' in key or ' copy' in key:
        flags.append('архив/копия')
    absolute = (SOURCE / path).as_posix()
    index.append(f"| [{path}](<{absolute}>) | {row.get('lines') or '—'} / {row['size']} | {purpose(row)} | {'; '.join(flags) or '—'} |")
index.extend(['', '## Файлы функций без регистрации CfgFunctions', '', 'Отсутствие регистрации не всегда ошибка: функция может компилироваться вручную, а файл может быть неактивным остатком. Для `FoundCommander` найден вызов из активной ветки и не найдено ручной регистрации.', ''])
index.extend('- `' + p + '`' for p in sorted(unregistered))
index.extend(['', '## Имена функций без найденного определения', '', 'Полный перечень лексических ссылок; часть находится в старых или неактивных ветках.', '', '| Имя | Первые места упоминания |', '|---|---|'])
for name, refs in sorted(unresolved.items()):
    index.append('| ' + refs[0]['symbol'] + ' | ' + '; '.join(f"`{r['path']}:{r['line']}`" for r in refs[:5]) + ' |')
(ROOT / 'FILE_INDEX_RU.md').write_text('\n'.join(index) + '\n', encoding='utf-8')

code_map = {
    'scope': 'Lexical references to DCW_fnc symbols, including quoted actions; not a runtime or fully resolved dynamic call graph.',
    'registeredCount': len(registered), 'definitions': definitions, 'references': references,
    'unresolvedReferences': unresolved, 'unregisteredFunctionFiles': unregistered,
    'fileGroups': dict(sorted(groups.items())),
}
(ROOT / 'CODE_MAP.json').write_text(json.dumps(code_map, indent=2, ensure_ascii=False), encoding='utf-8')
hash_errors = [row['path'] for row in manifest['files'] if hashlib.sha256((SOURCE / row['path']).read_bytes()).hexdigest() != row['sha256']]
print(json.dumps({'files': len(files), 'registered': len(registered), 'symbols': len(definitions), 'unregistered': unregistered, 'unresolved': list(unresolved), 'groups': dict(sorted(groups.items())), 'sourceHashErrors': hash_errors}, indent=2, ensure_ascii=False))
