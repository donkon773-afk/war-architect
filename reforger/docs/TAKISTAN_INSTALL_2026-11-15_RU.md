# Установка Takistan без управления рабочим столом

Дата: 15 ноября 2026, Киев. Игра: Arma Reforger 1.9.0.37.

Установлены официальные Workshop-пакеты в `C:\Users\Admin\Documents\My Games\ArmaReforger\addons`:

| Пакет | Версия | Workshop ID | Проверенный размер |
|---|---|---|---:|
| Takistan | 1.0.6 | 615EEBD9BDFEEE9B | 954 310 647 байт |
| ArmaTerrainCore | 1.1.10 | 60B524F7A5AE96A8 | 1 923 644 353 байта |
| Outside Terrain Core | 1.1.0 | 61F0D506562D9BC9 | 4 591 байт |

Скачивание выполнено официальным Arma Reforger Server через SteamCMD. Вспомогательный сервер использовал отдельный профиль, `127.0.0.1`, `visible:false`; мышь, клавиатура, буфер обмена и UI-автоматизация не использовались. Существующие игровые настройки не заменялись. После проверки временные процессы завершены.

Проверены размер и SHA-512 всех десяти файлов, указанных в манифестах Workshop. Проверка повторена по установленным копиям. Полные хеши: `../runtime/takistan-installed.json`.

## Проверка запуска

- Штатный сценарий: `{AE093AC2115FA23D}Missions/Takistan_Gamemaster.conf`.
- Сервер загрузил карту и достиг `SCR_BaseGameMode::OnGameStateChanged = GAME`.
- Обычный PC-клиент Diag загрузил установленный мир `{2D2F7B2E134D0C48}worlds/Takistan_Gamemaster/Takistan_Gamemaster.ent`, вошёл в offline game state и также достиг `GAME`. Запуск выполнялся в отдельном профиле с `-noFocus`; управление вводом не использовалось.
- В обоих журналах — ноль ошибок `SCRIPT (E)`.
- Это проверка загрузки с тремя необходимыми модами, а не длительного прохождения или совместимости со всеми прочими модами пользователя.

## Оставшиеся проблемы самой карты

В обеих проверках воспроизвелись **3450** сообщений `Attempting to insert an entity with invalid prefab resource GUID` и **16** ошибок переназначения материалов. Карта продолжила запуск, но это означает, что её полную совместимость с 1.9.0.37 нельзя считать подтверждённой. Возможны проблемы отдельных объектов и их сетевой репликации. Пакеты оставлены в оригинальном виде; их содержимое не исправлялось и контрольные суммы сохранены.

Журналы:

- `../runtime/takistan-server/logs/logs_2026-11-15_01-52-22/console.log`
- `../runtime/takistan-pc-world/logs/logs_2026-11-15_02-01-12/console.log`
- Машинный итог: `../runtime/takistan-verification-summary.json`

Дополнительная попытка проверки через Workshop API клиента не была засчитана: `SCR_AddonManager` не завершил асинхронный `OnItemsChecked`. Установка подтверждена независимыми манифестами и фактической загрузкой PC-мира, а не этой попыткой.

## Где открыть

После перезапуска Reforger найти в сценариях **Takistan Gamemaster**. При запросе игры включить Takistan и две перечисленные зависимости. Это штатный сценарий карты; отдельная сюжетная кампания Fractured Frontier 2038 пока является исходным прототипом и не установлена как готовая миссия.

Источники: [Takistan](https://reforger.armaplatform.com/workshop/615EEBD9BDFEEE9B-Takistan), [ArmaTerrainCore](https://reforger.armaplatform.com/workshop/60B524F7A5AE96A8-ArmaTerrainCore), [Outside Terrain Core](https://reforger.armaplatform.com/workshop/61F0D506562D9BC9-OutsideTerrainCore).
