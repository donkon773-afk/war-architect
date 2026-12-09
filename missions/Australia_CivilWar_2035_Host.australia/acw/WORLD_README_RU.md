# География сценария

`world.sqf` задаёт 35 опорных точек. Координаты имеют формат Arma `[восток, север, высота ATL]` в метрах; юго-запад карты — `[0,0]`, размер — 40960 м.

Карта — **Australia FIXED**, Workshop 3353444531. Установленный источник проверен 06.11.2026: `H:\SteamLibrary\steamapps\workshop\content\107410\3353444531\addons\australia.pbo`, `config.cpp`, `CfgWorlds >> australia >> Names` и `SecondaryAirports`. Реестр проекта: `docs/australia2038/data/australia-locations.json`. Для центров Леоноры, Налларбора, Дарвина, Пайн-Гэп, Порт-Линкольна, Мельбурна, Батерста, Брисбена и Хобарта использованы поправки существующей карты домов из `tools/build-australia2038.js`; это центры поселений, а не подписи на карте.

| Объект | X | Y | Назначение |
|---|---:|---:|---|
| Перт, штаб | 6896 | 18165 | Поиск свободной площадки базы |
| Перт, начало ВПП | 6113 | 17938 | Самолёты, направление 63.00445° |
| Перт, город | 5445 | 18695 | Ближайшие задания |
| Леонора | 9540 | 21428 | Ближняя сухопутная операция |
| Западная полоса | 8639.09 | 26518.7 | Полевой аэродром |
| Дарвин | 15823 | 33252 | Север |
| Пайн-Гэп | 19581 | 24086 | Центральная военная цель |
| Алис-Спрингс | 22068 | 25733 | Центральный узел |
| Аделаида | 24998 | 12799 | Южный узел |
| Мельбурн | 31125 | 11125 | Юго-восток |
| Сидней | 36573 | 12935 | Восток |
| Электростанция | 34866 | 11737 | Стратегическая цель |
| Брисбен | 38125 | 20125 | Северо-восток |
| База снабжения | 31692 | 25036 | Логистика |
| Хобарт | 33142 | 3909 | Тасмания; требуется переправа/авиация |

Остальные координаты перечислены непосредственно в `world.sqf`. Все точки — опорные: сухопутные объекты требуют `findEmptyPosition`/`BIS_fnc_findSafePos`, проверки воды и занятости. Координаты конфигурации подтверждены; фактическая проходимость площадок не проверялась запуском игры. Для самолётов нельзя использовать подпись аэропорта: реальная ось Perth находится в `SecondaryAirports >> ausrunwayperth`; направление рассчитано из `ilsDirection={-0.891,0.08,-0.4539}` как `atan2(x,z)+180`.

## Сборка и проверка

Минимальный набор для существующего изолированного QA проекта: CBA_A3 (450814997), CUP Terrains — Core (583496184), Australia FIXED (3353444531). Все три установлены. Для базовых юнитов и машин дополнительные фракционные моды не требуются.

Сборка из корня проекта:

```powershell
& '.\tools\pack-pbo.ps1' -SourceDir '.\missions\Australia_CivilWar_2035.australia' -OutputDir '.\dist\australia-civil-war' -OutputPbo 'Australia_CivilWar_2035.australia.pbo' -Mission
```

Разбор SQF без запуска движка:

```powershell
& '.\tools\vendor\sqfvm-2026.04.03\runtime\sqfvm_windows_x64\sqfvm.exe' -a --suppress-welcome --parse-only --input-sqf '.\missions\Australia_CivilWar_2035.australia\acw\world.sqf'
```

Для игрового QA использовать отдельную копию миссии `ACW_QA.australia`, уникальную папку `dist/australia-civil-war/qa/<run>/profile`, профиль `-name=ACWQA`, `-profiles=<полный путь>` и файл `-par=<полный путь>/mods.txt`. В `mods.txt` перечислить три указанных мода. Существующий `tools/start-australia2038.js` экспортирует `launchClient`, `missionInitArg`, `resolveArmaRoot`; `tools/run-becti-engine-audit.js` экспортирует `assertNoArmaProcesses`, `readArmaProcesses`, `modParameterLine`. Параметры запуска: `-noSplash -skipIntro -noPause -window -world=empty -profiles=... -name=ACWQA -par=...` плюс `missionInitArg('ACW_QA.australia', true)`. `launchClient(..., true)` требует работающий Steam и запускает отдельный процесс с `-multirun`. Тестовую PBO копировать в Missions только с `COPYFILE_EXCL`, запускать при отсутствии других клиентов Arma; удалять только эту копию после сверки содержимого. Основные профили и сохранения не затрагивать.
