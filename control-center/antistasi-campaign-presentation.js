'use strict';

/**
 * Antistasi Ultimate v12.0.3 - Russian Presentation Catalog & Formatters
 *
 * Pinned source evidence: A3A/addons/core/Params.hpp (SHA-256: F443C896B060EAA0D420D8F2B2E17C26E124022D4CD017D7C0BBDA2B8E527408)
 * Catalog schema version: 1
 * Total localized selectable parameters: 135
 * Blocked ambiguous parameters: 3 (EGVAR(ultimate,allowLockpickKits), EGVAR(ultimate,lockpickKitBreakChance), A3A_flagGarageBlock)
 */

const ANTISTASI_PRESENTATION_CATALOG = {
  "catalogId": "antistasi-ultimate-campaign-presentation-catalog-ru",
  "schemaVersion": 1,
  "version": "12.0.3-presentation.1",
  "generatedAt": "2026-10-30T17:32:33.132Z",
  "target": {
    "mod": "Antistasi Ultimate",
    "version": "12.0.3",
    "gitCommit": "ac1d1a2a449dcd8f09ebc43515f10c0ade22bd90",
    "sourceRef": "A3A/addons/core/Params.hpp"
  },
  "counts": {
    "selectableParams": 135,
    "categories": 16
  },
  "categories": {
    "Scenario": {
      "id": "Scenario",
      "title": "Сценарий и правила кампании",
      "description": "Основные режимы противостояния, условия победы и поражения, мировые события."
    },
    "Member": {
      "id": "Member",
      "title": "Права участников и доступ",
      "description": "Права постоянных участников, доступ гостей к командованию и наказания за тимкилл."
    },
    "Script": {
      "id": "Script",
      "title": "Скрипты и механики",
      "description": "Дополнительные скриптовые механики: перепаковка магазинов, буксировка техники."
    },
    "Timer": {
      "id": "Timer",
      "title": "Таймеры и автосохранение",
      "description": "Интервалы автосохранения, пороги AFK, таймеры очистки мусора и множитель времени."
    },
    "AI": {
      "id": "AI",
      "title": "Поведение и плотность ИИ",
      "description": "Радиусы спавна, плотность гражданских, найм ботов и поведение отрядов."
    },
    "RebelBalance": {
      "id": "RebelBalance",
      "title": "Баланс повстанцев (игроков)",
      "description": "Стартовые средства, приток людских ресурсов (HR), механики возрождения и быстрое перемещение."
    },
    "AIBalance": {
      "id": "AIBalance",
      "title": "Баланс вражеского ИИ",
      "description": "Ресурсы врага, агрессивность атак, точность стрельбы, время реакции и поддержка."
    },
    "MiscBalance": {
      "id": "MiscBalance",
      "title": "Общий баланс игры",
      "description": "Видимость маркеров игроков и баз, 3D-иконки раненых, арсенал снаряжения ИИ."
    },
    "BlackMarket": {
      "id": "BlackMarket",
      "title": "Чёрный рынок",
      "description": "Доступность торговца оружием, ассортимент и скидки на технику и снаряжение."
    },
    "Builder": {
      "id": "Builder",
      "title": "Строительство базы",
      "description": "Права на возведение укреплений, скорость постройки и лимиты сооружений."
    },
    "Unlocks": {
      "id": "Unlocks",
      "title": "Разблокировка арсенала",
      "description": "Пороги сбора трофеев для бесконечного открытия оружия, патронов и снаряжения."
    },
    "Crates": {
      "id": "Crates",
      "title": "Лут и содержимое ящиков",
      "description": "Ящики-сборщики добычи и лимиты трофейного оружия, патронов, взрывчатки и снаряжения."
    },
    "VehicleLoot": {
      "id": "VehicleLoot",
      "title": "Лут и взлом техники",
      "description": "Замки на вражеской технике и время вскрытия отмычками."
    },
    "MiscLoot": {
      "id": "MiscLoot",
      "title": "Прочий лут и снаряжение",
      "description": "Шансы выбивания шлема при ранении в голову и звуковые сигналы."
    },
    "Experimental": {
      "id": "Experimental",
      "title": "Экспериментальные параметры",
      "description": "Расширенные зоны захвата, отключение виртуальной артиллерии PATCOM и помощь раненым."
    },
    "Development": {
      "id": "Development",
      "title": "Отладка и логирование",
      "description": "Уровень детализации лог-файла .rpt и протоколирование консоли отладки."
    }
  },
  "params": {
    "gameMode": {
      "key": "gameMode",
      "category": "Scenario",
      "categoryTitle": "Сценарий и правила кампании",
      "title": "Режим игры",
      "description": "Выберите высокоуровневый режим игры. Изменение во время кампании может нарушить логику миссий; не менять в процессе миссии.",
      "technicalTerm": "gameMode ($STR_params_game_mode_title)",
      "defaultValue": 1,
      "defaultLabel": "Повст. vs Оккуп. vs Захват.",
      "values": [
        1,
        2,
        3
      ],
      "options": [
        {
          "value": 1,
          "label": "Повст. vs Оккуп. vs Захват.",
          "rawText": "$STR_params_game_mode_1"
        },
        {
          "value": 2,
          "label": "Повст. vs Оккуп. и Захват.",
          "rawText": "$STR_params_game_mode_2"
        },
        {
          "value": 3,
          "label": "Повст. vs Оккуп.",
          "rawText": "$STR_params_game_mode_3"
        }
      ],
      "optionsByValue": {
        "1": "Повст. vs Оккуп. vs Захват.",
        "2": "Повст. vs Оккуп. и Захват.",
        "3": "Повст. vs Оккуп."
      }
    },
    "areRivalsEnabled": {
      "key": "areRivalsEnabled",
      "category": "Scenario",
      "categoryTitle": "Сценарий и правила кампании",
      "title": "Соперничающая подфракция повстанцев",
      "description": "Включает или отключает соперничающую подфракцию повстанцев. При включении конкурирующие группы повстанцев будут действовать самостоятельно и могут мешать вашим операциям.",
      "technicalTerm": "areRivalsEnabled ($STR_params_areRivalsEnabled)",
      "defaultValue": 1,
      "defaultLabel": "Да",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет (классический Antitasi Plus)",
          "rawText": "$STR_params_areRivalsEnabled_0"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет (классический Antitasi Plus)",
        "1": "Да"
      }
    },
    "rivalsDifficulty": {
      "key": "rivalsDifficulty",
      "category": "Scenario",
      "categoryTitle": "Сценарий и правила кампании",
      "title": "Уровень сложности (активности) соперников-повстанцев",
      "description": "Устанавливает уровень активности соперничающей фракции повстанцев: более высокие настройки увеличивают частоту и агрессивность их действий.",
      "technicalTerm": "rivalsDifficulty ($STR_params_server_riv_difficulty)",
      "defaultValue": 2,
      "defaultLabel": "Обычный",
      "values": [
        1,
        2,
        3
      ],
      "options": [
        {
          "value": 1,
          "label": "Лёгкий",
          "rawText": "$STR_params_server_riv_difficulty_easy"
        },
        {
          "value": 2,
          "label": "Обычный",
          "rawText": "$STR_params_server_riv_difficulty_medium"
        },
        {
          "value": 3,
          "label": "Тяжёлый",
          "rawText": "$STR_params_server_riv_difficulty_hard"
        }
      ],
      "optionsByValue": {
        "1": "Лёгкий",
        "2": "Обычный",
        "3": "Тяжёлый"
      }
    },
    "victoryCondition": {
      "key": "victoryCondition",
      "category": "Scenario",
      "categoryTitle": "Сценарий и правила кампании",
      "title": "Условие победы",
      "description": "Обычная победа: Повстанцы имеют более высокую гражданскую поддержку, чем у оккупантов, и контролируют все военные базы и аэропорты. Полная победа: Повстанцы имеют большую гражданскую поддержку, чем обитатели, и контролируют все зоны. Экономическая победа: Деньги повстанцев превышают количество ресурсных зон в 100 000. Логистическая победа: Повстанцы контролируют все аэропорты, военные базы и морские порты. Политическая победа: Повстанцы имеют большую поддержку среди гражданского населения, чем у оккупантов.",
      "technicalTerm": "victoryCondition ($STR_A3AU_victory_condition)",
      "defaultValue": 0,
      "defaultLabel": "Нормальная победа",
      "values": [
        0,
        1,
        2,
        3,
        4
      ],
      "options": [
        {
          "value": 0,
          "label": "Нормальная победа",
          "rawText": "$STR_A3AU_normal_victory"
        },
        {
          "value": 1,
          "label": "Полная победа",
          "rawText": "$STR_A3AU_total_victory"
        },
        {
          "value": 2,
          "label": "Экономическая победа",
          "rawText": "$STR_A3AU_economic_victory"
        },
        {
          "value": 3,
          "label": "Логистическая победа",
          "rawText": "$STR_A3AU_logistical_victory"
        },
        {
          "value": 4,
          "label": "Политическая победа",
          "rawText": "$STR_A3AU_political_victory"
        }
      ],
      "optionsByValue": {
        "0": "Нормальная победа",
        "1": "Полная победа",
        "2": "Экономическая победа",
        "3": "Логистическая победа",
        "4": "Политическая победа"
      }
    },
    "lossCondition": {
      "key": "lossCondition",
      "category": "Scenario",
      "categoryTitle": "Сценарий и правила кампании",
      "title": "Условия поражения",
      "description": "Гибель населения: Более трети гражданского населения погибает. Потеря человеческих ресурсов: У повстанческой фракции заканчивается HR. Финансовые потери: У повстанческой фракции заканчиваются деньги. Хардкор: Возникают другие условия потерь.",
      "technicalTerm": "lossCondition ($STR_A3AU_loss_condition)",
      "defaultValue": 0,
      "defaultLabel": "Смерть населения",
      "values": [
        0,
        1,
        2,
        3
      ],
      "options": [
        {
          "value": 0,
          "label": "Смерть населения",
          "rawText": "$STR_A3AU_loss_condition_pop_death"
        },
        {
          "value": 1,
          "label": "Потери людских ресурсов",
          "rawText": "$STR_A3AU_loss_condition_hr"
        },
        {
          "value": 2,
          "label": "Финансовые потери",
          "rawText": "$STR_A3AU_loss_condition_money"
        },
        {
          "value": 3,
          "label": "ХАРДКОР",
          "rawText": "$STR_A3AU_loss_condition_all"
        }
      ],
      "optionsByValue": {
        "0": "Смерть населения",
        "1": "Потери людских ресурсов",
        "2": "Финансовые потери",
        "3": "ХАРДКОР"
      }
    },
    "areRandomEventsEnabled": {
      "key": "areRandomEventsEnabled",
      "category": "Scenario",
      "categoryTitle": "Сценарий и правила кампании",
      "title": "Включить случайные события",
      "description": "Включить или отключить случайные мировые события. При включении иногда могут происходить события, которые изменяют игровой процесс и создают разнообразие.",
      "technicalTerm": "areRandomEventsEnabled ($STR_params_randomEvents)",
      "defaultValue": 1,
      "defaultLabel": "Да",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "createAmbientSounds": {
      "key": "createAmbientSounds",
      "category": "Scenario",
      "categoryTitle": "Сценарий и правила кампании",
      "title": "Включить фоновые звуки",
      "description": "Включить фоновые звуки",
      "technicalTerm": "createAmbientSounds ($STR_A3AU_ambient_sounds)",
      "defaultValue": 1,
      "defaultLabel": "Да",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "membershipEnabled": {
      "key": "membershipEnabled",
      "category": "Member",
      "categoryTitle": "Права участников и доступ",
      "title": "Включить систему постоянных игроков",
      "description": "При включении постоянные участники сервера получают доступ к особым функциям и меньшим ограничениям на предметы; гости будут подвергаться ограничениям.",
      "technicalTerm": "membershipEnabled ($STR_params_server_membership_title)",
      "defaultValue": 1,
      "defaultLabel": "Да",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "A3A_guestCommander": {
      "key": "A3A_guestCommander",
      "category": "Member",
      "categoryTitle": "Права участников и доступ",
      "title": "Позволить гостям становиться Командирами, когда отсутствуют постоянные участники сервера",
      "description": "Разрешить гостям становиться Командирами, если нет подходящих участников. Это даёт временные права Командира.",
      "technicalTerm": "A3A_guestCommander ($STR_params_guestCommander)",
      "defaultValue": 1,
      "defaultLabel": "Да",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "tkPunish": {
      "key": "tkPunish",
      "category": "Member",
      "categoryTitle": "Права участников и доступ",
      "title": "Включить наказание за убийство союзников",
      "description": "Включить наказание за убийство товарищей по команде. Наказание может варьироваться в зависимости от типа инициатора (например, является ли администратором, является ли зевсом), убитого (игрок, ИИ в подчинении главнокомандующего и т.д.), и является ли это случайным столкновением или же результатом применения оружия.",
      "technicalTerm": "tkPunish ($STR_params_server_teamkill_title)",
      "defaultValue": 1,
      "defaultLabel": "Да",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "magRepack": {
      "key": "magRepack",
      "category": "Script",
      "categoryTitle": "Скрипты и механики",
      "title": "Включить Mag Repack?",
      "description": "При включении боеприпасы в инвентаре можно переупаковать, чтобы объединить частично заполненные магазины в полные магазины.",
      "technicalTerm": "magRepack ($STR_params_magRepack)",
      "defaultValue": 1,
      "defaultLabel": "Да",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "RRTurretMagazines": {
      "key": "RRTurretMagazines",
      "category": "Script",
      "categoryTitle": "Скрипты и механики",
      "title": "Включить Turret Magazine Repacking?",
      "description": "При включении магазины турели или башни техники можно переупаковать, чтобы объединить частично заполненные магазины в полные магазины.",
      "technicalTerm": "RRTurretMagazines ($STR_params_ReloadRepackTurretMagazines)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "newCarTowing": {
      "key": "newCarTowing",
      "category": "Script",
      "categoryTitle": "Скрипты и механики",
      "title": "Улучшенная буксировка колёсного транспорта",
      "description": "Включает улучшенное поведение при буксировке колёсных транспортных средств, делая восстановление и буксировку надежнее.",
      "technicalTerm": "newCarTowing ($STR_params_newCarTowing)",
      "defaultValue": 1,
      "defaultLabel": "Да",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "autoSave": {
      "key": "autoSave",
      "category": "Timer",
      "categoryTitle": "Таймеры и автосохранение",
      "title": "Включить автосохранение (каждые X минут)",
      "description": "Включить или отключить периодические автосохранения. При включении миссия будет автоматически сохраняться через заданный интервал.",
      "technicalTerm": "autoSave ($STR_params_autosave_title)",
      "defaultValue": 1,
      "defaultLabel": "Да",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "autoSaveInterval": {
      "key": "autoSaveInterval",
      "category": "Timer",
      "categoryTitle": "Таймеры и автосохранение",
      "title": "Интервал автосохранения кампании",
      "description": "Периодичность автоматического сохранения игрового прогресса (в минутах).",
      "technicalTerm": "autoSaveInterval (минуты)",
      "defaultValue": 3600,
      "defaultLabel": "60 мин.",
      "values": [
        600,
        1200,
        1800,
        3600,
        5400
      ],
      "options": [
        {
          "value": 600,
          "label": "10 мин.",
          "rawText": "10"
        },
        {
          "value": 1200,
          "label": "20 мин.",
          "rawText": "20"
        },
        {
          "value": 1800,
          "label": "30 мин.",
          "rawText": "30"
        },
        {
          "value": 3600,
          "label": "60 мин.",
          "rawText": "60"
        },
        {
          "value": 5400,
          "label": "90 мин.",
          "rawText": "90"
        }
      ],
      "optionsByValue": {
        "600": "10 мин.",
        "1200": "20 мин.",
        "1800": "30 мин.",
        "3600": "60 мин.",
        "5400": "90 мин."
      }
    },
    "A3A_idleTimeout": {
      "key": "A3A_idleTimeout",
      "category": "Timer",
      "categoryTitle": "Таймеры и автосохранение",
      "title": "Таймаут неактивности игрока (AFK)",
      "description": "Время отсутствия действий (в минутах), после которого игрок помечается как AFK.",
      "technicalTerm": "A3A_idleTimeout (минуты)",
      "defaultValue": 300,
      "defaultLabel": "5 мин.",
      "values": [
        120,
        300,
        900,
        1800,
        -1
      ],
      "options": [
        {
          "value": 120,
          "label": "2 мин.",
          "rawText": "2"
        },
        {
          "value": 300,
          "label": "5 мин.",
          "rawText": "5"
        },
        {
          "value": 900,
          "label": "15 мин.",
          "rawText": "15"
        },
        {
          "value": 1800,
          "label": "30 мин.",
          "rawText": "30"
        },
        {
          "value": -1,
          "label": "Отключено",
          "rawText": "$STR_params_afk_disabled"
        }
      ],
      "optionsByValue": {
        "120": "2 мин.",
        "300": "5 мин.",
        "900": "15 мин.",
        "1800": "30 мин.",
        "-1": "Отключено"
      }
    },
    "A3A_isUAVAFK": {
      "key": "A3A_isUAVAFK",
      "category": "Timer",
      "categoryTitle": "Таймеры и автосохранение",
      "title": "Должен ли игрок считаться неактивным, управляя БПЛА?",
      "description": "Если включено, управление БПЛА будет считаться неактивностью, и игрок будет помечен AFK, если включен таймер неактивности.",
      "technicalTerm": "A3A_isUAVAFK ($STR_params_afk_uav)",
      "defaultValue": 1,
      "defaultLabel": "Да",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "A3A_isZeusAFK": {
      "key": "A3A_isZeusAFK",
      "category": "Timer",
      "categoryTitle": "Таймеры и автосохранение",
      "title": "Должен ли игрок считаться неактивным, управляя Zeus?",
      "description": "Если включено, управление Zeus будет считаться неактивностью, и игрок будет помечен AFK, если включен таймер неактивности",
      "technicalTerm": "A3A_isZeusAFK ($STR_params_afk_zeus)",
      "defaultValue": 1,
      "defaultLabel": "Да",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "A3A_GCThreshold": {
      "key": "A3A_GCThreshold",
      "category": "Timer",
      "categoryTitle": "Таймеры и автосохранение",
      "title": "Интервал очистки мусора (Garbage Collector)",
      "description": "Период (в часах), через который запускается автоматическая очистка уничтоженной техники и тел с карты.",
      "technicalTerm": "A3A_GCThreshold (часы)",
      "defaultValue": -1,
      "defaultLabel": "Отключено",
      "values": [
        3600,
        7200,
        10800,
        14400,
        -1
      ],
      "options": [
        {
          "value": 3600,
          "label": "1 ч.",
          "rawText": "1"
        },
        {
          "value": 7200,
          "label": "2 ч.",
          "rawText": "2"
        },
        {
          "value": 10800,
          "label": "3 ч.",
          "rawText": "3"
        },
        {
          "value": 14400,
          "label": "4 ч.",
          "rawText": "4"
        },
        {
          "value": -1,
          "label": "Отключено",
          "rawText": "$STR_params_afk_disabled"
        }
      ],
      "optionsByValue": {
        "3600": "1 ч.",
        "7200": "2 ч.",
        "10800": "3 ч.",
        "14400": "4 ч.",
        "-1": "Отключено"
      }
    },
    "settingsTimeMultiplier": {
      "key": "settingsTimeMultiplier",
      "category": "Timer",
      "categoryTitle": "Таймеры и автосохранение",
      "title": "Множитель времени",
      "description": "Множитель времени регулирует, насколько быстро в игровом мире проходит время относительно реального (например, 1:24 — день в игре проходит за один реальный час).",
      "technicalTerm": "settingsTimeMultiplier ($STR_params_timeMultiplier)",
      "defaultValue": 1,
      "defaultLabel": "1:1 (Нормальный)",
      "values": [
        1,
        2,
        3,
        4,
        6,
        8,
        12,
        24
      ],
      "options": [
        {
          "value": 1,
          "label": "1:1 (Нормальный)",
          "rawText": "$STR_params_timeMultiplier_0"
        },
        {
          "value": 2,
          "label": "1:2 (день = 12 часов)",
          "rawText": "$STR_params_timeMultiplier_1"
        },
        {
          "value": 3,
          "label": "1:3 (день = 8 часов)",
          "rawText": "$STR_params_timeMultiplier_2"
        },
        {
          "value": 4,
          "label": "1:4 (день = 6 часов)",
          "rawText": "$STR_params_timeMultiplier_3"
        },
        {
          "value": 6,
          "label": "1:6 (день = 4 часа)",
          "rawText": "$STR_params_timeMultiplier_4"
        },
        {
          "value": 8,
          "label": "1:8 (день = 3 часа)",
          "rawText": "$STR_params_timeMultiplier_5"
        },
        {
          "value": 12,
          "label": "1:12 (день = 2 часа)",
          "rawText": "$STR_params_timeMultiplier_6"
        },
        {
          "value": 24,
          "label": "1:24 (день = 1 час)",
          "rawText": "$STR_params_timeMultiplier_7"
        }
      ],
      "optionsByValue": {
        "1": "1:1 (Нормальный)",
        "2": "1:2 (день = 12 часов)",
        "3": "1:3 (день = 8 часов)",
        "4": "1:4 (день = 6 часов)",
        "6": "1:6 (день = 4 часа)",
        "8": "1:8 (день = 3 часа)",
        "12": "1:12 (день = 2 часа)",
        "24": "1:24 (день = 1 час)"
      }
    },
    "distanceSPWN": {
      "key": "distanceSPWN",
      "category": "AI",
      "categoryTitle": "Поведение и плотность ИИ",
      "title": "Радиус спавна противников и событий вокруг игрока",
      "description": "Дистанция (в метрах), в пределах которой симулируются и появляются отряды, гарнизоны и миссии.",
      "technicalTerm": "distanceSPWN (метры)",
      "defaultValue": 1100,
      "defaultLabel": "1100 м (1.1 км)",
      "values": [
        700,
        800,
        900,
        1000,
        1100,
        1200,
        1300,
        1400,
        1500
      ],
      "options": [
        {
          "value": 700,
          "label": "700 м",
          "rawText": "700"
        },
        {
          "value": 800,
          "label": "800 м",
          "rawText": "800"
        },
        {
          "value": 900,
          "label": "900 м",
          "rawText": "900"
        },
        {
          "value": 1000,
          "label": "1000 м (1.0 км)",
          "rawText": "1000"
        },
        {
          "value": 1100,
          "label": "1100 м (1.1 км)",
          "rawText": "1100"
        },
        {
          "value": 1200,
          "label": "1200 м (1.2 км)",
          "rawText": "1200"
        },
        {
          "value": 1300,
          "label": "1300 м (1.3 км)",
          "rawText": "1300"
        },
        {
          "value": 1400,
          "label": "1400 м (1.4 км)",
          "rawText": "1400"
        },
        {
          "value": 1500,
          "label": "1500 м (1.5 км)",
          "rawText": "1500"
        }
      ],
      "optionsByValue": {
        "700": "700 м",
        "800": "800 м",
        "900": "900 м",
        "1000": "1000 м (1.0 км)",
        "1100": "1100 м (1.1 км)",
        "1200": "1200 м (1.2 км)",
        "1300": "1300 м (1.3 км)",
        "1400": "1400 м (1.4 км)",
        "1500": "1500 м (1.5 км)"
      }
    },
    "enemyNearDistance": {
      "key": "enemyNearDistance",
      "category": "AI",
      "categoryTitle": "Поведение и плотность ИИ",
      "title": "Дистанция обнаружения ближайших врагов",
      "description": "Радиус (в метрах), в котором присутствие противника блокирует быстрый перенос штаба, фаст-тревел или отдых.",
      "technicalTerm": "enemyNearDistance (метры)",
      "defaultValue": 300,
      "defaultLabel": "300 м",
      "values": [
        100,
        200,
        300,
        400,
        500
      ],
      "options": [
        {
          "value": 100,
          "label": "100 м",
          "rawText": "100"
        },
        {
          "value": 200,
          "label": "200 м",
          "rawText": "200"
        },
        {
          "value": 300,
          "label": "300 м",
          "rawText": "300"
        },
        {
          "value": 400,
          "label": "400 м",
          "rawText": "400"
        },
        {
          "value": 500,
          "label": "500 м",
          "rawText": "500"
        }
      ],
      "optionsByValue": {
        "100": "100 м",
        "200": "200 м",
        "300": "300 м",
        "400": "400 м",
        "500": "500 м"
      }
    },
    "globalCivilianMax": {
      "key": "globalCivilianMax",
      "category": "AI",
      "categoryTitle": "Поведение и плотность ИИ",
      "title": "Максимальное количество гражданских на сервере",
      "description": "Максимальное число гражданских на сервере. Более высокие значения повышают заселённость мира, но могут влиять на производительность.",
      "technicalTerm": "globalCivilianMax ($STR_params_global_civilian_max)",
      "defaultValue": 5,
      "defaultLabel": "5 гражданских",
      "values": [
        0,
        2,
        5,
        10,
        15,
        20,
        25,
        30
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет (отключено)",
          "rawText": "0"
        },
        {
          "value": 2,
          "label": "2 гражданских",
          "rawText": "2"
        },
        {
          "value": 5,
          "label": "5 гражданских",
          "rawText": "5"
        },
        {
          "value": 10,
          "label": "10 гражданских",
          "rawText": "10"
        },
        {
          "value": 15,
          "label": "15 гражданских",
          "rawText": "15"
        },
        {
          "value": 20,
          "label": "20 гражданских",
          "rawText": "20"
        },
        {
          "value": 25,
          "label": "25 гражданских",
          "rawText": "25"
        },
        {
          "value": 30,
          "label": "30 гражданских",
          "rawText": "30"
        }
      ],
      "optionsByValue": {
        "0": "Нет (отключено)",
        "2": "2 гражданских",
        "5": "5 гражданских",
        "10": "10 гражданских",
        "15": "15 гражданских",
        "20": "20 гражданских",
        "25": "25 гражданских",
        "30": "30 гражданских"
      }
    },
    "maxCiviliansPerTown": {
      "key": "maxCiviliansPerTown",
      "category": "AI",
      "categoryTitle": "Поведение и плотность ИИ",
      "title": "Максимальное количество гражданских на населенный пункт",
      "description": "Максимальное количество гражданских, разрешённое в городе; ограничивает локальную плотность населения, чтобы избежать проблем с производительностью.",
      "technicalTerm": "maxCiviliansPerTown ($STR_params_civ_per_town)",
      "defaultValue": 2,
      "defaultLabel": "2 на город",
      "values": [
        0,
        2,
        5,
        10,
        15
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет (отключено)",
          "rawText": "0"
        },
        {
          "value": 2,
          "label": "2 на город",
          "rawText": "2"
        },
        {
          "value": 5,
          "label": "5 на город",
          "rawText": "5"
        },
        {
          "value": 10,
          "label": "10 на город",
          "rawText": "10"
        },
        {
          "value": 15,
          "label": "15 на город",
          "rawText": "15"
        }
      ],
      "optionsByValue": {
        "0": "Нет (отключено)",
        "2": "2 на город",
        "5": "5 на город",
        "10": "10 на город",
        "15": "15 на город"
      }
    },
    "civTraffic": {
      "key": "civTraffic",
      "category": "AI",
      "categoryTitle": "Поведение и плотность ИИ",
      "title": "Уровень гражданского автомобильного трафика",
      "description": "Управляет плотностью гражданского автомобильного трафика на карте; более высокие значения увеличивают количество гражданских машин.",
      "technicalTerm": "civTraffic ($STR_params_civ_traffic)",
      "defaultValue": 2,
      "defaultLabel": "Средний",
      "values": [
        0,
        1,
        2,
        4
      ],
      "options": [
        {
          "value": 0,
          "label": "Отсутствует",
          "rawText": "$STR_params_civ_traffic_none"
        },
        {
          "value": 1,
          "label": "Низкий",
          "rawText": "$STR_params_civ_traffic_low"
        },
        {
          "value": 2,
          "label": "Средний",
          "rawText": "$STR_params_civ_traffic_medium"
        },
        {
          "value": 4,
          "label": "Высокий",
          "rawText": "$STR_params_civ_traffic_high"
        }
      ],
      "optionsByValue": {
        "0": "Отсутствует",
        "1": "Низкий",
        "2": "Средний",
        "4": "Высокий"
      }
    },
    "allowCivDialog": {
      "key": "allowCivDialog",
      "category": "AI",
      "categoryTitle": "Поведение и плотность ИИ",
      "title": "Разрешить разговаривать с гражданскими",
      "description": "Разрешает или запрещает игрокам взаимодействовать с гражданскими через систему диалогов; отключение запрещает диалоги с гражданскими.",
      "technicalTerm": "allowCivDialog ($STR_params_allowCivDialog)",
      "defaultValue": 1,
      "defaultLabel": "Да",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "zombiesUncapped": {
      "key": "zombiesUncapped",
      "category": "AI",
      "categoryTitle": "Поведение и плотность ИИ",
      "title": "Включить неограниченное появление зомби",
      "description": "Разрешить зомби продолжать появляться после достижения настроенного глобального числа гражданских. Увеличивает общее количество появившихся зомби в 2-3 раза.",
      "technicalTerm": "zombiesUncapped ($STR_A3AU_uncap_zombie_spawn)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "plusGarrison": {
      "key": "plusGarrison",
      "category": "AI",
      "categoryTitle": "Поведение и плотность ИИ",
      "title": "Использовать старую логику появления гарнизонов из Plus",
      "description": "Использовать старую логику спавна гарнизонов из Plus. Менее точно учитывает изменения уровня войны.",
      "technicalTerm": "plusGarrison ($STR_A3AU_old_garrison_spawn)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "radiomanSupport": {
      "key": "radiomanSupport",
      "category": "AI",
      "categoryTitle": "Поведение и плотность ИИ",
      "title": "Кто вызывает поддержку",
      "description": "Контролирует, какой тип вражеских солдат ИИ может вызывать поддержку. Выбор командира отряда приведет к вызову большего количества поддержек, так как в большинстве составов групп больше командиров отрядов, чем радистов.",
      "technicalTerm": "radiomanSupport ($STR_A3AU_radioman_support)",
      "defaultValue": 0,
      "defaultLabel": "Радист",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Радист",
          "rawText": "$STR_A3AU_dialogs_radioman_support"
        },
        {
          "value": 1,
          "label": "Лидер команды",
          "rawText": "$STR_A3AU_dialogs_squadleader_support"
        }
      ],
      "optionsByValue": {
        "0": "Радист",
        "1": "Лидер команды"
      }
    },
    "playerRecruitAI": {
      "key": "playerRecruitAI",
      "category": "AI",
      "categoryTitle": "Поведение и плотность ИИ",
      "title": "Разрешить игрокам нанимать ИИ",
      "description": "Разрешить игрокам нанимать ИИ-бойцов. При включении игроки могут нанимать сдавшихся врагов ИИ в свою фракцию, либо увеличивая ЛР, либо добавляя личный состав в отряд игрока.",
      "technicalTerm": "playerRecruitAI ($STR_params_playerRecruitAI)",
      "defaultValue": 1,
      "defaultLabel": "Включено",
      "values": [
        1,
        0
      ],
      "options": [
        {
          "value": 1,
          "label": "Включено",
          "rawText": "$STR_params_afk_enabled"
        },
        {
          "value": 0,
          "label": "Отключено",
          "rawText": "$STR_params_afk_disabled"
        }
      ],
      "optionsByValue": {
        "0": "Отключено",
        "1": "Включено"
      }
    },
    "recruitToPlayerSquad": {
      "key": "recruitToPlayerSquad",
      "category": "AI",
      "categoryTitle": "Поведение и плотность ИИ",
      "title": "Позволить игрокам нанимать вражеских ИИ в свой отряд",
      "description": "При включении присоединившиеся ИИ будут вступать в отряд игрока напрямую, а не возвращаться в штаб-квартиру, чтобы пополнить резерв ЛР повстанцев.",
      "technicalTerm": "recruitToPlayerSquad ($STR_params_recruitToPlayerSquad)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "aiControlTime": {
      "key": "aiControlTime",
      "category": "AI",
      "categoryTitle": "Поведение и плотность ИИ",
      "title": "Ограничение времени управления ИИ",
      "description": "Устанавливает максимальное допустимое время (в секундах), в течение которого игрок может управлять ИИ-бойцом перед возвратом управления ИИ.",
      "technicalTerm": "aiControlTime ($STR_params_aiControlTime)",
      "defaultValue": 60,
      "defaultLabel": "60 сек.",
      "values": [
        30,
        60,
        90,
        120
      ],
      "options": [
        {
          "value": 30,
          "label": "30 сек.",
          "rawText": "30"
        },
        {
          "value": 60,
          "label": "60 сек.",
          "rawText": "60"
        },
        {
          "value": 90,
          "label": "90 сек.",
          "rawText": "90"
        },
        {
          "value": 120,
          "label": "120 сек.",
          "rawText": "120"
        }
      ],
      "optionsByValue": {
        "30": "30 сек.",
        "60": "60 сек.",
        "90": "90 сек.",
        "120": "120 сек."
      }
    },
    "unconsciousPossessAi": {
      "key": "unconsciousPossessAi",
      "category": "AI",
      "categoryTitle": "Поведение и плотность ИИ",
      "title": "Разрешить игрокам управлять ИИ-соотрядниками при потере сознания",
      "description": "Разрешить игрокам управлять ИИ, находясь без сознания; включение может позволить тяжелораненным игрокам кратковременно влиять на сражение.",
      "technicalTerm": "unconsciousPossessAi ($STR_params_unconsciousAiPossess)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "loadoutsToGenerate": {
      "key": "loadoutsToGenerate",
      "category": "AI",
      "categoryTitle": "Поведение и плотность ИИ",
      "title": "Количество комплектов снаряжения для каждого типа бойцов",
      "description": "Создаёт указанное количество вариантов снаряжения для каждого типа ИИ-бойцов. Большее значение повышает разнообразие, но может существенно увеличить время загрузки.",
      "technicalTerm": "loadoutsToGenerate ($STR_params_loadoutsToGenerate)",
      "defaultValue": 5,
      "defaultLabel": "5 комплектов снаряжения",
      "values": [
        5,
        10,
        15,
        20
      ],
      "options": [
        {
          "value": 5,
          "label": "5 комплектов снаряжения",
          "rawText": "5"
        },
        {
          "value": 10,
          "label": "10 комплектов снаряжения",
          "rawText": "10"
        },
        {
          "value": 15,
          "label": "15 комплектов снаряжения",
          "rawText": "15"
        },
        {
          "value": 20,
          "label": "20 комплектов снаряжения",
          "rawText": "20"
        }
      ],
      "optionsByValue": {
        "5": "5 комплектов снаряжения",
        "10": "10 комплектов снаряжения",
        "15": "15 комплектов снаряжения",
        "20": "20 комплектов снаряжения"
      }
    },
    "initialPlayerMoney": {
      "key": "initialPlayerMoney",
      "category": "RebelBalance",
      "categoryTitle": "Баланс повстанцев (игроков)",
      "title": "Начальные деньги игрока",
      "description": "Определяет начальную сумму денег, с которой начинается каждый игрок.",
      "technicalTerm": "initialPlayerMoney ($STR_params_playerStartingMoney)",
      "defaultValue": 500,
      "defaultLabel": "$500",
      "values": [
        0,
        100,
        200,
        500,
        1000,
        2500
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет (отключено)",
          "rawText": "0"
        },
        {
          "value": 100,
          "label": "$100",
          "rawText": "100"
        },
        {
          "value": 200,
          "label": "$200",
          "rawText": "200"
        },
        {
          "value": 500,
          "label": "$500",
          "rawText": "500"
        },
        {
          "value": 1000,
          "label": "$1 000",
          "rawText": "1000"
        },
        {
          "value": 2500,
          "label": "$2 500",
          "rawText": "2500"
        }
      ],
      "optionsByValue": {
        "0": "Нет (отключено)",
        "100": "$100",
        "200": "$200",
        "500": "$500",
        "1000": "$1 000",
        "2500": "$2 500"
      }
    },
    "initialFactionMoney": {
      "key": "initialFactionMoney",
      "category": "RebelBalance",
      "categoryTitle": "Баланс повстанцев (игроков)",
      "title": "Начальные деньги фракции повстанцев",
      "description": "Устанавливает начальный капитал фракции повстанцев; влияет на раннее строительство и варианты поддержки.",
      "technicalTerm": "initialFactionMoney ($STR_params_rebelFactionStartingMoney)",
      "defaultValue": 1000,
      "defaultLabel": "$1 000",
      "values": [
        0,
        1000,
        2500,
        5000,
        10000
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет (отключено)",
          "rawText": "0"
        },
        {
          "value": 1000,
          "label": "$1 000",
          "rawText": "1000"
        },
        {
          "value": 2500,
          "label": "$2 500",
          "rawText": "2500"
        },
        {
          "value": 5000,
          "label": "$5 000",
          "rawText": "5000"
        },
        {
          "value": 10000,
          "label": "$10 000",
          "rawText": "10000"
        }
      ],
      "optionsByValue": {
        "0": "Нет (отключено)",
        "1000": "$1 000",
        "2500": "$2 500",
        "5000": "$5 000",
        "10000": "$10 000"
      }
    },
    "deathPenalty": {
      "key": "deathPenalty",
      "category": "RebelBalance",
      "categoryTitle": "Баланс повстанцев (игроков)",
      "title": "Штраф игроку при смерти (Сколько денег будет потеряно при смерти)",
      "description": "Процент денег, теряемых игроком при смерти. Более высокие значения увеличивают финансовый риск смерти. Игроки должны периодически жертвовать деньги фракции, чтобы минимизировать риск финансовых потерь при смерти.",
      "technicalTerm": "deathPenalty ($STR_params_deathPenalty)",
      "defaultValue": 30,
      "defaultLabel": "$30",
      "values": [
        0,
        15,
        30,
        50,
        75,
        100
      ],
      "options": [
        {
          "value": 0,
          "label": "Без штрафа",
          "rawText": "0%"
        },
        {
          "value": 15,
          "label": "$15",
          "rawText": "15%"
        },
        {
          "value": 30,
          "label": "$30",
          "rawText": "30%"
        },
        {
          "value": 50,
          "label": "$50",
          "rawText": "50%"
        },
        {
          "value": 75,
          "label": "$75",
          "rawText": "75%"
        },
        {
          "value": 100,
          "label": "$100",
          "rawText": "100%"
        }
      ],
      "optionsByValue": {
        "0": "Без штрафа",
        "15": "$15",
        "30": "$30",
        "50": "$50",
        "75": "$75",
        "100": "$100"
      }
    },
    "initialHr": {
      "key": "initialHr",
      "category": "RebelBalance",
      "categoryTitle": "Баланс повстанцев (игроков)",
      "title": "Начальные людские ресурсы",
      "description": "Начальные людские ресурсы, доступные фракции повстанцев в начале кампании.",
      "technicalTerm": "initialHr ($STR_params_initialHr)",
      "defaultValue": 8,
      "defaultLabel": "8 рекрутов (HR)",
      "values": [
        0,
        8,
        16,
        24,
        32,
        50
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет (отключено)",
          "rawText": "0"
        },
        {
          "value": 8,
          "label": "8 рекрутов (HR)",
          "rawText": "8"
        },
        {
          "value": 16,
          "label": "16 рекрутов (HR)",
          "rawText": "16"
        },
        {
          "value": 24,
          "label": "24 рекрутов (HR)",
          "rawText": "24"
        },
        {
          "value": 32,
          "label": "32 рекрутов (HR)",
          "rawText": "32"
        },
        {
          "value": 50,
          "label": "50 рекрутов (HR)",
          "rawText": "50"
        }
      ],
      "optionsByValue": {
        "0": "Нет (отключено)",
        "8": "8 рекрутов (HR)",
        "16": "16 рекрутов (HR)",
        "24": "24 рекрутов (HR)",
        "32": "32 рекрутов (HR)",
        "50": "50 рекрутов (HR)"
      }
    },
    "limitHR": {
      "key": "limitHR",
      "category": "RebelBalance",
      "categoryTitle": "Баланс повстанцев (игроков)",
      "title": "Лимит пула людских ресурсов (HR Cap)",
      "description": "Ограничивает максимальный запас рекрутов повстанцев относительно подконтрольного населения карты.",
      "technicalTerm": "limitHR ($STR_params_enable_HR_cap)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        25,
        50,
        75,
        100,
        200
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 25,
          "label": "x0.25 (25% от населения)",
          "rawText": "x0.25"
        },
        {
          "value": 50,
          "label": "x0.50 (50% от населения)",
          "rawText": "x0.5"
        },
        {
          "value": 75,
          "label": "x0.75 (75% от населения)",
          "rawText": "x0.75"
        },
        {
          "value": 100,
          "label": "x1.00 (100% от населения)",
          "rawText": "x1.0"
        },
        {
          "value": 200,
          "label": "x2.00 (200% от населения)",
          "rawText": "x2.0"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "25": "x0.25 (25% от населения)",
        "50": "x0.50 (50% от населения)",
        "75": "x0.75 (75% от населения)",
        "100": "x1.00 (100% от населения)",
        "200": "x2.00 (200% от населения)"
      }
    },
    "overallHRGain": {
      "key": "overallHRGain",
      "category": "RebelBalance",
      "categoryTitle": "Баланс повстанцев (игроков)",
      "title": "Общий множитель притока людских ресурсов (HR)",
      "description": "Общий множитель притока очков HR. При низких значениях (например 10%) пассивный доход снижен, но увеличен доход за спасение беженцев.",
      "technicalTerm": "overallHRGain ($STR_params_overall_HR_gain)",
      "defaultValue": 50,
      "defaultLabel": "50%",
      "values": [
        1,
        10,
        20,
        30,
        40,
        50,
        60,
        70,
        80,
        90,
        100
      ],
      "options": [
        {
          "value": 1,
          "label": "1%",
          "rawText": "1%"
        },
        {
          "value": 10,
          "label": "10% (минимум пассива, бонус за спасения)",
          "rawText": "10%"
        },
        {
          "value": 20,
          "label": "20%",
          "rawText": "20%"
        },
        {
          "value": 30,
          "label": "30%",
          "rawText": "30%"
        },
        {
          "value": 40,
          "label": "40%",
          "rawText": "40%"
        },
        {
          "value": 50,
          "label": "50%",
          "rawText": "50%"
        },
        {
          "value": 60,
          "label": "60%",
          "rawText": "60%"
        },
        {
          "value": 70,
          "label": "70%",
          "rawText": "70%"
        },
        {
          "value": 80,
          "label": "80%",
          "rawText": "80%"
        },
        {
          "value": 90,
          "label": "90%",
          "rawText": "90%"
        },
        {
          "value": 100,
          "label": "100% (стандарт)",
          "rawText": "100%"
        }
      ],
      "optionsByValue": {
        "1": "1%",
        "10": "10% (минимум пассива, бонус за спасения)",
        "20": "20%",
        "30": "30%",
        "40": "40%",
        "50": "50%",
        "60": "60%",
        "70": "70%",
        "80": "80%",
        "90": "90%",
        "100": "100% (стандарт)"
      }
    },
    "loseHROnDeath": {
      "key": "loseHROnDeath",
      "category": "RebelBalance",
      "categoryTitle": "Баланс повстанцев (игроков)",
      "title": "Потеря людских ресурсов (HR) при смерти игрока",
      "description": "Определяет, теряет ли фракция повстанцев очки HR (Human Resources) при гибели игрока.",
      "technicalTerm": "loseHROnDeath ($STR_A3AU_hr_loss)",
      "defaultValue": 0,
      "defaultLabel": "Отключено",
      "values": [
        0,
        1,
        2
      ],
      "options": [
        {
          "value": 0,
          "label": "Отключено",
          "rawText": "$STR_A3AU_no_hr_loss"
        },
        {
          "value": 1,
          "label": "Включено",
          "rawText": "$STR_A3AU_yes_hr_loss"
        },
        {
          "value": 2,
          "label": "Включено (с оповещениями HUD)",
          "rawText": "$STR_A3AU_yes_hr_loss_w_msg"
        }
      ],
      "optionsByValue": {
        "0": "Отключено",
        "1": "Включено",
        "2": "Включено (с оповещениями HUD)"
      }
    },
    "maxSupportPoints": {
      "key": "maxSupportPoints",
      "category": "RebelBalance",
      "categoryTitle": "Баланс повстанцев (игроков)",
      "title": "Максимальное количество очков поддержки",
      "description": "Максимальное количество очков поддержки, которыми может обладать игрок/фракция; влияет на доступность вызовов поддержки.",
      "technicalTerm": "maxSupportPoints ($STR_params_maxSupportPoints)",
      "defaultValue": 3,
      "defaultLabel": "3",
      "values": [
        1,
        2,
        3,
        4,
        5,
        6
      ],
      "options": [
        {
          "value": 1,
          "label": "Да (включено)",
          "rawText": "1"
        },
        {
          "value": 2,
          "label": "2",
          "rawText": "2"
        },
        {
          "value": 3,
          "label": "3",
          "rawText": "3"
        },
        {
          "value": 4,
          "label": "4",
          "rawText": "4"
        },
        {
          "value": 5,
          "label": "5",
          "rawText": "5"
        },
        {
          "value": 6,
          "label": "6",
          "rawText": "6"
        }
      ],
      "optionsByValue": {
        "1": "Да (включено)",
        "2": "2",
        "3": "3",
        "4": "4",
        "5": "5",
        "6": "6"
      }
    },
    "pistolStart": {
      "key": "pistolStart",
      "category": "RebelBalance",
      "categoryTitle": "Баланс повстанцев (игроков)",
      "title": "Старт только с разблокированными пистолетами",
      "description": "При включении единственным разблокированным оружием, которое будут иметь повстанцы в начале кампании, будут пистолеты.",
      "technicalTerm": "pistolStart ($STR_params_pistolStart)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "startWithLongRangeRadio": {
      "key": "startWithLongRangeRadio",
      "category": "RebelBalance",
      "categoryTitle": "Баланс повстанцев (игроков)",
      "title": "[TFAR] Начинать с рюкзаком ДВ-радиосвязи",
      "description": "Добавить радиостанцию большой дальности в начальное снаряжение повстанцев при запуске игры.",
      "technicalTerm": "startWithLongRangeRadio ($STR_params_startWithLongRangeRadio)",
      "defaultValue": 1,
      "defaultLabel": "Да",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "aceFood": {
      "key": "aceFood",
      "category": "RebelBalance",
      "categoryTitle": "Баланс повстанцев (игроков)",
      "title": "[ACE] Начинать игру с запасом еды",
      "description": "Добавить продуктовый набор ACE в начальное снаряжение повстанцев при запуске игры.",
      "technicalTerm": "aceFood ($STR_params_aceFood)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "enableSpectrumDevice": {
      "key": "enableSpectrumDevice",
      "category": "RebelBalance",
      "categoryTitle": "Баланс повстанцев (игроков)",
      "title": "Разрешить возможность взлома с помощью spectrum device (Contact DLC)",
      "description": "Переключает доступность spectrum device и его эффекты в игре.",
      "technicalTerm": "enableSpectrumDevice ($STR_params_enableSpectrumDevice)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "reviveKitsEnabled": {
      "key": "reviveKitsEnabled",
      "category": "RebelBalance",
      "categoryTitle": "Баланс повстанцев (игроков)",
      "title": "Включить наборы восстановления боеспособности",
      "description": "Бесконечные наборы для возрождения, которые автоматически возрождают игроков при тяжёлом ранении, если экипированы.",
      "technicalTerm": "reviveKitsEnabled ($STR_params_reviveKitsEnabled)",
      "defaultValue": 1,
      "defaultLabel": "Да",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "A3A_reviveTime": {
      "key": "A3A_reviveTime",
      "category": "RebelBalance",
      "categoryTitle": "Баланс повстанцев (игроков)",
      "title": "Время до поднятия игрока на ноги",
      "description": "Время (в секундах), необходимое для возрождения игрока.",
      "technicalTerm": "A3A_reviveTime ($STR_params_revive_time)",
      "defaultValue": 16,
      "defaultLabel": "16 сек.",
      "values": [
        8,
        12,
        16,
        24,
        32
      ],
      "options": [
        {
          "value": 8,
          "label": "8 сек.",
          "rawText": "8"
        },
        {
          "value": 12,
          "label": "12 сек.",
          "rawText": "12"
        },
        {
          "value": 16,
          "label": "16 сек.",
          "rawText": "16"
        },
        {
          "value": 24,
          "label": "24 сек.",
          "rawText": "24"
        },
        {
          "value": 32,
          "label": "32 сек.",
          "rawText": "32"
        }
      ],
      "optionsByValue": {
        "8": "8 сек.",
        "12": "12 сек.",
        "16": "16 сек.",
        "24": "24 сек.",
        "32": "32 сек."
      }
    },
    "A3A_selfReviveMethods": {
      "key": "A3A_selfReviveMethods",
      "category": "RebelBalance",
      "categoryTitle": "Баланс повстанцев (игроков)",
      "title": "Способы самовозрождения активированны",
      "description": "Нет: Игроки не могут возрождаться самостоятельно. Выдержка: Игроки могут возрождаться самостоятельно, если у них есть аптечка.",
      "technicalTerm": "A3A_selfReviveMethods ($STR_A3A_Params_selfReviveMethods_title)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Выдержка",
          "rawText": "$STR_A3A_Params_selfReviveMethods_withstand"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Выдержка"
      }
    },
    "useDownedNotification": {
      "key": "useDownedNotification",
      "category": "RebelBalance",
      "categoryTitle": "Баланс повстанцев (игроков)",
      "title": "Уведомлять игроков при тяжёлом ранении",
      "description": "Нет: Игроки не получают уведомления о падении других игроков. Да: Уведомлять других игроков в глобальном чате, когда игроки падают.",
      "technicalTerm": "useDownedNotification ($STR_A3AU_use_downed_notification)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "rallyPointSpawnCount": {
      "key": "rallyPointSpawnCount",
      "category": "RebelBalance",
      "categoryTitle": "Баланс повстанцев (игроков)",
      "title": "Сколько раз можно использовать точку сбора?",
      "description": "Управляет количеством раз, которое может быть использована точка сбора (пункт назначения для быстрого перемещения), прежде чем она будет удалена.",
      "technicalTerm": "rallyPointSpawnCount ($STR_params_rallyPointSpawnCount)",
      "defaultValue": 10,
      "defaultLabel": "10 возрожд.",
      "values": [
        3,
        5,
        10,
        15,
        20,
        30,
        0
      ],
      "options": [
        {
          "value": 3,
          "label": "3 возрожд.",
          "rawText": "3"
        },
        {
          "value": 5,
          "label": "5 возрожд.",
          "rawText": "5"
        },
        {
          "value": 10,
          "label": "10 возрожд.",
          "rawText": "10"
        },
        {
          "value": 15,
          "label": "15 возрожд.",
          "rawText": "15"
        },
        {
          "value": 20,
          "label": "20 возрожд.",
          "rawText": "20"
        },
        {
          "value": 30,
          "label": "30 возрожд.",
          "rawText": "30"
        },
        {
          "value": 0,
          "label": "Отключено",
          "rawText": "$STR_params_afk_disabled"
        }
      ],
      "optionsByValue": {
        "0": "Отключено",
        "3": "3 возрожд.",
        "5": "5 возрожд.",
        "10": "10 возрожд.",
        "15": "15 возрожд.",
        "20": "20 возрожд.",
        "30": "30 возрожд."
      }
    },
    "staminaEnabled": {
      "key": "staminaEnabled",
      "category": "RebelBalance",
      "categoryTitle": "Баланс повстанцев (игроков)",
      "title": "Включить выносливость (Vanilla)",
      "description": "Включить систему выносливости (Vanilla) при игре без ACE или других модов, которые изменяют выносливость.",
      "technicalTerm": "staminaEnabled ($STR_A3AU_stamina_enabled)",
      "defaultValue": 1,
      "defaultLabel": "Да",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "fatigueEnabled": {
      "key": "fatigueEnabled",
      "category": "RebelBalance",
      "categoryTitle": "Баланс повстанцев (игроков)",
      "title": "Включить усталость (Vanilla)",
      "description": "Включить систему усталости (Vanilla) при игре без ACE или других модов, которые изменяют усталость.",
      "technicalTerm": "fatigueEnabled ($STR_A3AU_fatigue_enabled)",
      "defaultValue": 1,
      "defaultLabel": "Да",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "swayEnabled": {
      "key": "swayEnabled",
      "category": "RebelBalance",
      "categoryTitle": "Баланс повстанцев (игроков)",
      "title": "Раскачивание оружия % (Vanilla)",
      "description": "Установите статический процент раскачивания оружия при игре без ACE или других модов, которые изменяют раскачивание оружия.",
      "technicalTerm": "swayEnabled ($STR_A3AU_sway_enabled)",
      "defaultValue": 100,
      "defaultLabel": "100% раскачивания",
      "values": [
        0,
        25,
        50,
        75,
        100
      ],
      "options": [
        {
          "value": 0,
          "label": "0% раскачивания",
          "rawText": "0%"
        },
        {
          "value": 25,
          "label": "25% раскачивания",
          "rawText": "25%"
        },
        {
          "value": 50,
          "label": "50% раскачивания",
          "rawText": "50%"
        },
        {
          "value": 75,
          "label": "75% раскачивания",
          "rawText": "75%"
        },
        {
          "value": 100,
          "label": "100% раскачивания",
          "rawText": "100%"
        }
      ],
      "optionsByValue": {
        "0": "0% раскачивания",
        "25": "25% раскачивания",
        "50": "50% раскачивания",
        "75": "75% раскачивания",
        "100": "100% раскачивания"
      }
    },
    "A3A_removeRestore": {
      "key": "A3A_removeRestore",
      "category": "RebelBalance",
      "categoryTitle": "Баланс повстанцев (игроков)",
      "title": "Скрыть опцию «Восстановить отряды» в ящике техники",
      "description": "Отключает пункт «Восстановить ближайшие отряды» (Restore nearby units) в меню ящика техники.",
      "technicalTerm": "A3A_removeRestore ($STR_A3A_Params_removeRestore_title)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "limitedFT": {
      "key": "limitedFT",
      "category": "RebelBalance",
      "categoryTitle": "Баланс повстанцев (игроков)",
      "title": "Пункты назначения для быстрого перемещения",
      "description": "Управляет ограничениями быстрого перемещения: определяет разрешённые пункты назначения и отправные точки.",
      "technicalTerm": "limitedFT ($STR_params_allowFT)",
      "defaultValue": 0,
      "defaultLabel": "Любая дружественная позиция",
      "values": [
        0,
        1,
        2,
        3
      ],
      "options": [
        {
          "value": 0,
          "label": "Любая дружественная позиция",
          "rawText": "$STR_params_allowFT_0"
        },
        {
          "value": 1,
          "label": "Только аэропорты, военные базы и штаб",
          "rawText": "$STR_params_allowFT_1"
        },
        {
          "value": 2,
          "label": "Только между аэропортами, военными базами и штаб-квартирой",
          "rawText": "$STR_params_allowFT_2"
        },
        {
          "value": 3,
          "label": "Отсутствует",
          "rawText": "$STR_params_civ_traffic_none"
        }
      ],
      "optionsByValue": {
        "0": "Любая дружественная позиция",
        "1": "Только аэропорты, военные базы и штаб",
        "2": "Только между аэропортами, военными базами и штаб-квартирой",
        "3": "Отсутствует"
      }
    },
    "fastTravelEnemyCheck": {
      "key": "fastTravelEnemyCheck",
      "category": "RebelBalance",
      "categoryTitle": "Баланс повстанцев (игроков)",
      "title": "Проверка на наличие врагов при быстром перемещении",
      "description": "При проверке на наличие врагов поблизости перед быстрым перемещением, должна ли проверка проводиться только рядом с игроком, или также рядом с техникой и бойцами в его отряде?",
      "technicalTerm": "fastTravelEnemyCheck ($STR_params_fastTravelEnemyCheck)",
      "defaultValue": 0,
      "defaultLabel": "Проверять только игроков",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Проверять только игроков",
          "rawText": "$STR_params_fastTravelEnemyCheck_player"
        },
        {
          "value": 1,
          "label": "Проверять весь отряд игрока (стиль обычного Antistasi)",
          "rawText": "$STR_params_fastTravelEnemyCheck_team"
        }
      ],
      "optionsByValue": {
        "0": "Проверять только игроков",
        "1": "Проверять весь отряд игрока (стиль обычного Antistasi)"
      }
    },
    "unflipPersonCount": {
      "key": "unflipPersonCount",
      "category": "RebelBalance",
      "categoryTitle": "Баланс повстанцев (игроков)",
      "title": "Сколько человек требуется, чтобы перевернуть транспортное средство?",
      "description": "Количество персонала поблизости, необходимое для переворачивания опрокинутого транспортного средства.",
      "technicalTerm": "unflipPersonCount ($STR_params_unflipPersonCount)",
      "defaultValue": 3,
      "defaultLabel": "3 чел.",
      "values": [
        1,
        2,
        3,
        4
      ],
      "options": [
        {
          "value": 1,
          "label": "Да (включено)",
          "rawText": "1"
        },
        {
          "value": 2,
          "label": "2 чел.",
          "rawText": "2"
        },
        {
          "value": 3,
          "label": "3 чел.",
          "rawText": "3"
        },
        {
          "value": 4,
          "label": "4 чел.",
          "rawText": "4"
        }
      ],
      "optionsByValue": {
        "1": "Да (включено)",
        "2": "2 чел.",
        "3": "3 чел.",
        "4": "4 чел."
      }
    },
    "A3A_rebelGarrisonLimit": {
      "key": "A3A_rebelGarrisonLimit",
      "category": "RebelBalance",
      "categoryTitle": "Баланс повстанцев (игроков)",
      "title": "Предельный размер гарнизона повстанцев",
      "description": "Максимальное число нанятых повстанцев, охраняющих один аванпост, ресурс или авиабазу.",
      "technicalTerm": "A3A_rebelGarrisonLimit ($STR_params_rebelGarrisonLimit)",
      "defaultValue": 24,
      "defaultLabel": "24 бойцов",
      "values": [
        -1,
        16,
        24,
        32
      ],
      "options": [
        {
          "value": -1,
          "label": "Без ограничений (∞)",
          "rawText": "∞"
        },
        {
          "value": 16,
          "label": "16 бойцов",
          "rawText": "16"
        },
        {
          "value": 24,
          "label": "24 бойцов",
          "rawText": "24"
        },
        {
          "value": 32,
          "label": "32 бойцов",
          "rawText": "32"
        }
      ],
      "optionsByValue": {
        "16": "16 бойцов",
        "24": "24 бойцов",
        "32": "32 бойцов",
        "-1": "Без ограничений (∞)"
      }
    },
    "A3A_rebelGarrisonGroupSize": {
      "key": "A3A_rebelGarrisonGroupSize",
      "category": "RebelBalance",
      "categoryTitle": "Баланс повстанцев (игроков)",
      "title": "Размер патрульной группы в гарнизоне",
      "description": "Количество бойцов повстанцев, объединяемых в один патрульный отряд внутри гарнизона.",
      "technicalTerm": "A3A_rebelGarrisonGroupSize ($STR_params_rebelGarrisonGroupSize)",
      "defaultValue": 8,
      "defaultLabel": "8 бойцов в группе",
      "values": [
        2,
        4,
        6,
        8,
        10,
        12,
        14,
        16
      ],
      "options": [
        {
          "value": 2,
          "label": "2 бойцов в группе",
          "rawText": "2"
        },
        {
          "value": 4,
          "label": "4 бойцов в группе",
          "rawText": "4"
        },
        {
          "value": 6,
          "label": "6 бойцов в группе",
          "rawText": "6"
        },
        {
          "value": 8,
          "label": "8 бойцов в группе",
          "rawText": "8"
        },
        {
          "value": 10,
          "label": "10 бойцов в группе",
          "rawText": "10"
        },
        {
          "value": 12,
          "label": "12 бойцов в группе",
          "rawText": "12"
        },
        {
          "value": 14,
          "label": "14 бойцов в группе",
          "rawText": "14"
        },
        {
          "value": 16,
          "label": "16 бойцов в группе",
          "rawText": "16"
        }
      ],
      "optionsByValue": {
        "2": "2 бойцов в группе",
        "4": "4 бойцов в группе",
        "6": "6 бойцов в группе",
        "8": "8 бойцов в группе",
        "10": "10 бойцов в группе",
        "12": "12 бойцов в группе",
        "14": "14 бойцов в группе",
        "16": "16 бойцов в группе"
      }
    },
    "A3A_enemyBalanceMul": {
      "key": "A3A_enemyBalanceMul",
      "category": "AIBalance",
      "categoryTitle": "Баланс вражеского ИИ",
      "title": "Общий баланс вражеских ресурсов",
      "description": "Регулирует общее масштабирование ресурсов врага; более высокие значения увеличивают ресурсы врага во время кампании.",
      "technicalTerm": "A3A_enemyBalanceMul ($STR_params_overall_enemy_res_balance)",
      "defaultValue": 11,
      "defaultLabel": "1.1x (110% ресурсов)",
      "values": [
        4,
        6,
        8,
        10,
        11,
        12,
        13,
        14,
        17,
        20,
        24,
        28
      ],
      "options": [
        {
          "value": 4,
          "label": "0.4x (40% ресурсов)",
          "rawText": "0.4x"
        },
        {
          "value": 6,
          "label": "0.6x (60% ресурсов)",
          "rawText": "0.6x"
        },
        {
          "value": 8,
          "label": "0.8x (80% ресурсов)",
          "rawText": "0.8x"
        },
        {
          "value": 10,
          "label": "1.0x (100% / стандартные ресурсы)",
          "rawText": "1.0x"
        },
        {
          "value": 11,
          "label": "1.1x (110% ресурсов)",
          "rawText": "1.1x"
        },
        {
          "value": 12,
          "label": "1.2x (120% ресурсов)",
          "rawText": "1.2x"
        },
        {
          "value": 13,
          "label": "1.3x (130% ресурсов)",
          "rawText": "1.3x"
        },
        {
          "value": 14,
          "label": "1.4x (140% ресурсов)",
          "rawText": "1.4x"
        },
        {
          "value": 17,
          "label": "1.7x (170% ресурсов)",
          "rawText": "1.7x"
        },
        {
          "value": 20,
          "label": "2.0x (200% ресурсов)",
          "rawText": "2.0x"
        },
        {
          "value": 24,
          "label": "2.4x (240% ресурсов)",
          "rawText": "2.4x"
        },
        {
          "value": 28,
          "label": "2.8x (280% ресурсов)",
          "rawText": "2.8x"
        }
      ],
      "optionsByValue": {
        "4": "0.4x (40% ресурсов)",
        "6": "0.6x (60% ресурсов)",
        "8": "0.8x (80% ресурсов)",
        "10": "1.0x (100% / стандартные ресурсы)",
        "11": "1.1x (110% ресурсов)",
        "12": "1.2x (120% ресурсов)",
        "13": "1.3x (130% ресурсов)",
        "14": "1.4x (140% ресурсов)",
        "17": "1.7x (170% ресурсов)",
        "20": "2.0x (200% ресурсов)",
        "24": "2.4x (240% ресурсов)",
        "28": "2.8x (280% ресурсов)"
      }
    },
    "A3A_enemyAttackMul": {
      "key": "A3A_enemyAttackMul",
      "category": "AIBalance",
      "categoryTitle": "Баланс вражеского ИИ",
      "title": "Баланс вражеских атак (относительно общего баланса)",
      "description": "Определяет, как вражеские ресурсы, используемые для атак, масштабируются относительно общего баланса ресурсов.",
      "technicalTerm": "A3A_enemyAttackMul ($STR_params_response_balance)",
      "defaultValue": 10,
      "defaultLabel": "1.0x (стандартная частота атак)",
      "values": [
        4,
        6,
        8,
        10,
        12,
        14,
        17,
        20,
        24,
        28
      ],
      "options": [
        {
          "value": 4,
          "label": "0.4x (более редкие атаки)",
          "rawText": "0.4x"
        },
        {
          "value": 6,
          "label": "0.6x (более редкие атаки)",
          "rawText": "0.6x"
        },
        {
          "value": 8,
          "label": "0.8x (более редкие атаки)",
          "rawText": "0.8x"
        },
        {
          "value": 10,
          "label": "1.0x (стандартная частота атак)",
          "rawText": "1.0x"
        },
        {
          "value": 12,
          "label": "1.2x (более частые атаки)",
          "rawText": "1.2x"
        },
        {
          "value": 14,
          "label": "1.4x (более частые атаки)",
          "rawText": "1.4x"
        },
        {
          "value": 17,
          "label": "1.7x (более частые атаки)",
          "rawText": "1.7x"
        },
        {
          "value": 20,
          "label": "2.0x (более частые атаки)",
          "rawText": "2.0x"
        },
        {
          "value": 24,
          "label": "2.4x (более частые атаки)",
          "rawText": "2.4x"
        },
        {
          "value": 28,
          "label": "2.8x (более частые атаки)",
          "rawText": "2.8x"
        }
      ],
      "optionsByValue": {
        "4": "0.4x (более редкие атаки)",
        "6": "0.6x (более редкие атаки)",
        "8": "0.8x (более редкие атаки)",
        "10": "1.0x (стандартная частота атак)",
        "12": "1.2x (более частые атаки)",
        "14": "1.4x (более частые атаки)",
        "17": "1.7x (более частые атаки)",
        "20": "2.0x (более частые атаки)",
        "24": "2.4x (более частые атаки)",
        "28": "2.8x (более частые атаки)"
      }
    },
    "A3A_invaderBalanceMul": {
      "key": "A3A_invaderBalanceMul",
      "category": "AIBalance",
      "categoryTitle": "Баланс вражеского ИИ",
      "title": "Множитель ресурсов для захватчиков относительно оккупантов",
      "description": "Регулирует множитель ресурсов для захватчиков относительно оккупантов.",
      "technicalTerm": "A3A_invaderBalanceMul ($STR_params_resource_balance_inv)",
      "defaultValue": 12,
      "defaultLabel": "1.2x к ресурсам оккупантов",
      "values": [
        10,
        11,
        12,
        13,
        14,
        15,
        16,
        17,
        18,
        19,
        20
      ],
      "options": [
        {
          "value": 10,
          "label": "1.0x (равно оккупантам)",
          "rawText": "1.0x"
        },
        {
          "value": 11,
          "label": "1.1x к ресурсам оккупантов",
          "rawText": "1.1x"
        },
        {
          "value": 12,
          "label": "1.2x к ресурсам оккупантов",
          "rawText": "1.2x"
        },
        {
          "value": 13,
          "label": "1.3x к ресурсам оккупантов",
          "rawText": "1.3x"
        },
        {
          "value": 14,
          "label": "1.4x к ресурсам оккупантов",
          "rawText": "1.4x"
        },
        {
          "value": 15,
          "label": "1.5x к ресурсам оккупантов",
          "rawText": "1.5x"
        },
        {
          "value": 16,
          "label": "1.6x к ресурсам оккупантов",
          "rawText": "1.6x"
        },
        {
          "value": 17,
          "label": "1.7x к ресурсам оккупантов",
          "rawText": "1.7x"
        },
        {
          "value": 18,
          "label": "1.8x к ресурсам оккупантов",
          "rawText": "1.8x"
        },
        {
          "value": 19,
          "label": "1.9x к ресурсам оккупантов",
          "rawText": "1.9x"
        },
        {
          "value": 20,
          "label": "2.0x (вдвое больше оккупантов)",
          "rawText": "2.0x"
        }
      ],
      "optionsByValue": {
        "10": "1.0x (равно оккупантам)",
        "11": "1.1x к ресурсам оккупантов",
        "12": "1.2x к ресурсам оккупантов",
        "13": "1.3x к ресурсам оккупантов",
        "14": "1.4x к ресурсам оккупантов",
        "15": "1.5x к ресурсам оккупантов",
        "16": "1.6x к ресурсам оккупантов",
        "17": "1.7x к ресурсам оккупантов",
        "18": "1.8x к ресурсам оккупантов",
        "19": "1.9x к ресурсам оккупантов",
        "20": "2.0x (вдвое больше оккупантов)"
      }
    },
    "enablePunishments": {
      "key": "enablePunishments",
      "category": "AIBalance",
      "categoryTitle": "Баланс вражеского ИИ",
      "title": "Включить наказания захватчиков",
      "description": "Включить или отключить отправку атак фракцией захватчиков для окончательного уничтожения контролируемых повстанцами населённых пунктов.",
      "technicalTerm": "enablePunishments ($STR_params_enablePunishments)",
      "defaultValue": 1,
      "defaultLabel": "Включено",
      "values": [
        1,
        0
      ],
      "options": [
        {
          "value": 1,
          "label": "Включено",
          "rawText": "$STR_params_afk_enabled"
        },
        {
          "value": 0,
          "label": "Отключено",
          "rawText": "$STR_params_afk_disabled"
        }
      ],
      "optionsByValue": {
        "0": "Отключено",
        "1": "Включено"
      }
    },
    "townSkirmishChance": {
      "key": "townSkirmishChance",
      "category": "AIBalance",
      "categoryTitle": "Баланс вражеского ИИ",
      "title": "Шанс сражения за город",
      "description": "Процентная вероятность того, что сражения будут происходить, чтобы гражданские города стали дружественными.",
      "technicalTerm": "townSkirmishChance ($STR_params_townSkirmishChance)",
      "defaultValue": 40,
      "defaultLabel": "40%",
      "values": [
        0,
        10,
        20,
        30,
        40,
        50,
        60,
        70,
        80,
        90,
        100
      ],
      "options": [
        {
          "value": 0,
          "label": "0%",
          "rawText": "0%"
        },
        {
          "value": 10,
          "label": "10%",
          "rawText": "10%"
        },
        {
          "value": 20,
          "label": "20%",
          "rawText": "20%"
        },
        {
          "value": 30,
          "label": "30%",
          "rawText": "30%"
        },
        {
          "value": 40,
          "label": "40%",
          "rawText": "40%"
        },
        {
          "value": 50,
          "label": "50%",
          "rawText": "50%"
        },
        {
          "value": 60,
          "label": "60%",
          "rawText": "60%"
        },
        {
          "value": 70,
          "label": "70%",
          "rawText": "70%"
        },
        {
          "value": 80,
          "label": "80%",
          "rawText": "80%"
        },
        {
          "value": 90,
          "label": "90%",
          "rawText": "90%"
        },
        {
          "value": 100,
          "label": "100%",
          "rawText": "100%"
        }
      ],
      "optionsByValue": {
        "0": "0%",
        "10": "10%",
        "20": "20%",
        "30": "30%",
        "40": "40%",
        "50": "50%",
        "60": "60%",
        "70": "70%",
        "80": "80%",
        "90": "90%",
        "100": "100%"
      }
    },
    "A3A_enemyResponseTime": {
      "key": "A3A_enemyResponseTime",
      "category": "AIBalance",
      "categoryTitle": "Баланс вражеского ИИ",
      "title": "Скорость реакции авиации противника",
      "description": "Измените время, необходимое для реакции вражеской поддержки. Общее время также зависит от уровня агрессии вражеской фракции.",
      "technicalTerm": "A3A_enemyResponseTime ($STR_A3A_Params_enemyResponseTime_title)",
      "defaultValue": 10,
      "defaultLabel": "Нормально",
      "values": [
        20,
        15,
        10,
        7,
        5
      ],
      "options": [
        {
          "value": 20,
          "label": "Очень медленно",
          "rawText": "$STR_A3A_Params_generic_veryslow"
        },
        {
          "value": 15,
          "label": "Медленно",
          "rawText": "$STR_A3A_Params_generic_slow"
        },
        {
          "value": 10,
          "label": "Нормально",
          "rawText": "$STR_A3A_Params_generic_normal"
        },
        {
          "value": 7,
          "label": "Быстро",
          "rawText": "$STR_A3A_Params_generic_fast"
        },
        {
          "value": 5,
          "label": "Очень быстро",
          "rawText": "$STR_A3A_Params_generic_veryfast"
        }
      ],
      "optionsByValue": {
        "5": "Очень быстро",
        "7": "Быстро",
        "10": "Нормально",
        "15": "Медленно",
        "20": "Очень медленно"
      }
    },
    "A3A_attackHQProximityMul": {
      "key": "A3A_attackHQProximityMul",
      "category": "AIBalance",
      "categoryTitle": "Баланс вражеского ИИ",
      "title": "Предпочтение врага атаковать цели повстанцев ближе к их штабу",
      "description": "Коэффициент, влияющий на вероятность атаки фракциями врагов целей повстанцев, расположенных ближе к штабу повстанцев.",
      "technicalTerm": "A3A_attackHQProximityMul ($STR_params_enemyPref)",
      "defaultValue": 3,
      "defaultLabel": "3x (фокус на базу и штаб)",
      "values": [
        1,
        2,
        3,
        5,
        8
      ],
      "options": [
        {
          "value": 1,
          "label": "Без изменений",
          "rawText": "$STR_params_enemyPref_nc"
        },
        {
          "value": 2,
          "label": "2x (фокус на базу и штаб)",
          "rawText": "2x"
        },
        {
          "value": 3,
          "label": "3x (фокус на базу и штаб)",
          "rawText": "3x"
        },
        {
          "value": 5,
          "label": "5x (фокус на базу и штаб)",
          "rawText": "5x"
        },
        {
          "value": 8,
          "label": "8x (фокус на базу и штаб)",
          "rawText": "8x"
        }
      ],
      "optionsByValue": {
        "1": "Без изменений",
        "2": "2x (фокус на базу и штаб)",
        "3": "3x (фокус на базу и штаб)",
        "5": "5x (фокус на базу и штаб)",
        "8": "8x (фокус на базу и штаб)"
      }
    },
    "A3A_enemySkillMul": {
      "key": "A3A_enemySkillMul",
      "category": "AIBalance",
      "categoryTitle": "Баланс вражеского ИИ",
      "title": "Навык вражеских ИИ-солдат (также под влиянием общих настроек игры или сервера)",
      "description": "Общий модификатор навыка ИИ союзников. Общий навык также зависит от уровня подготовки повстанцев и не может превышать настроенный навык ИИ в Arma 3 server.cfg.",
      "technicalTerm": "A3A_enemySkillMul ($STR_params_A3A_enemySkillMul)",
      "defaultValue": 2,
      "defaultLabel": "Обычный",
      "values": [
        0,
        1,
        2,
        3,
        4
      ],
      "options": [
        {
          "value": 0,
          "label": "Очень низкий",
          "rawText": "$STR_params_A3A_enemySkillMul_veasy"
        },
        {
          "value": 1,
          "label": "Низкий",
          "rawText": "$STR_params_A3A_enemySkillMul_easy"
        },
        {
          "value": 2,
          "label": "Обычный",
          "rawText": "$STR_params_A3A_enemySkillMul_medium"
        },
        {
          "value": 3,
          "label": "Высокий",
          "rawText": "$STR_params_A3A_enemySkillMul_hard"
        },
        {
          "value": 4,
          "label": "Очень высокий",
          "rawText": "$STR_params_A3A_enemySkillMul_vhard"
        }
      ],
      "optionsByValue": {
        "0": "Очень низкий",
        "1": "Низкий",
        "2": "Обычный",
        "3": "Высокий",
        "4": "Очень высокий"
      }
    },
    "A3A_rebelSkillMul": {
      "key": "A3A_rebelSkillMul",
      "category": "AIBalance",
      "categoryTitle": "Баланс вражеского ИИ",
      "title": "Навык дружественных ИИ-бойцов (помимо общих настроек игры или сервера)",
      "description": "Общий модификатор навыка ИИ союзников. Общий навык также зависит от уровня подготовки повстанцев и не может превышать настроенный навык ИИ в Arma 3 server.cfg.",
      "technicalTerm": "A3A_rebelSkillMul ($STR_params_A3A_rebelSkillMul)",
      "defaultValue": 2,
      "defaultLabel": "Обычный",
      "values": [
        0,
        1,
        2,
        3,
        4
      ],
      "options": [
        {
          "value": 0,
          "label": "Очень низкий",
          "rawText": "$STR_params_A3A_enemySkillMul_veasy"
        },
        {
          "value": 1,
          "label": "Низкий",
          "rawText": "$STR_params_A3A_enemySkillMul_easy"
        },
        {
          "value": 2,
          "label": "Обычный",
          "rawText": "$STR_params_A3A_enemySkillMul_medium"
        },
        {
          "value": 3,
          "label": "Высокий",
          "rawText": "$STR_params_A3A_enemySkillMul_hard"
        },
        {
          "value": 4,
          "label": "Очень высокий",
          "rawText": "$STR_params_A3A_enemySkillMul_vhard"
        }
      ],
      "optionsByValue": {
        "0": "Очень низкий",
        "1": "Низкий",
        "2": "Обычный",
        "3": "Высокий",
        "4": "Очень высокий"
      }
    },
    "aiAccuracyCeiling": {
      "key": "aiAccuracyCeiling",
      "category": "AIBalance",
      "categoryTitle": "Баланс вражеского ИИ",
      "title": "Максимальная точность вражеских ИИ-бойцов",
      "description": "Определяет максимальную точность вражеских ИИ; более высокие значения делают врагов точнее в бою.",
      "technicalTerm": "aiAccuracyCeiling ($STR_params_aiAccuracyCeiling)",
      "defaultValue": 45,
      "defaultLabel": "45% точности",
      "values": [
        10,
        20,
        30,
        40,
        45,
        50,
        60,
        70,
        80,
        90,
        100
      ],
      "options": [
        {
          "value": 10,
          "label": "10% точности",
          "rawText": "0.1"
        },
        {
          "value": 20,
          "label": "20% точности",
          "rawText": "0.2"
        },
        {
          "value": 30,
          "label": "30% точности",
          "rawText": "0.3"
        },
        {
          "value": 40,
          "label": "40% точности",
          "rawText": "0.4"
        },
        {
          "value": 45,
          "label": "45% точности",
          "rawText": "0.45"
        },
        {
          "value": 50,
          "label": "50% точности",
          "rawText": "0.5"
        },
        {
          "value": 60,
          "label": "60% точности",
          "rawText": "0.6"
        },
        {
          "value": 70,
          "label": "70% точности",
          "rawText": "0.7"
        },
        {
          "value": 80,
          "label": "80% точности",
          "rawText": "0.8"
        },
        {
          "value": 90,
          "label": "90% точности",
          "rawText": "0.9"
        },
        {
          "value": 100,
          "label": "100% точности",
          "rawText": "1"
        }
      ],
      "optionsByValue": {
        "10": "10% точности",
        "20": "20% точности",
        "30": "30% точности",
        "40": "40% точности",
        "45": "45% точности",
        "50": "50% точности",
        "60": "60% точности",
        "70": "70% точности",
        "80": "80% точности",
        "90": "90% точности",
        "100": "100% точности"
      }
    },
    "unconChanceEny": {
      "key": "unconChanceEny",
      "category": "AIBalance",
      "categoryTitle": "Баланс вражеского ИИ",
      "title": "Шанс вражеского ИИ потерять сознание",
      "description": "Вероятность того, что раненый вражеский ИИ потеряет сознание, а не погибнет после получения достаточного урона",
      "technicalTerm": "unconChanceEny ($STR_params_unconChanceEny)",
      "defaultValue": 10,
      "defaultLabel": "10% шанс потери сознания",
      "values": [
        0,
        1,
        2,
        3,
        4,
        5,
        6,
        7,
        8,
        9,
        10
      ],
      "options": [
        {
          "value": 0,
          "label": "0% шанс потери сознания",
          "rawText": "0%"
        },
        {
          "value": 1,
          "label": "1% шанс потери сознания",
          "rawText": "10%"
        },
        {
          "value": 2,
          "label": "2% шанс потери сознания",
          "rawText": "20%"
        },
        {
          "value": 3,
          "label": "3% шанс потери сознания",
          "rawText": "30%"
        },
        {
          "value": 4,
          "label": "4% шанс потери сознания",
          "rawText": "40%"
        },
        {
          "value": 5,
          "label": "5% шанс потери сознания",
          "rawText": "50%"
        },
        {
          "value": 6,
          "label": "6% шанс потери сознания",
          "rawText": "60%"
        },
        {
          "value": 7,
          "label": "7% шанс потери сознания",
          "rawText": "70%"
        },
        {
          "value": 8,
          "label": "8% шанс потери сознания",
          "rawText": "80%"
        },
        {
          "value": 9,
          "label": "9% шанс потери сознания",
          "rawText": "90%"
        },
        {
          "value": 10,
          "label": "10% шанс потери сознания",
          "rawText": "100%"
        }
      ],
      "optionsByValue": {
        "0": "0% шанс потери сознания",
        "1": "1% шанс потери сознания",
        "2": "2% шанс потери сознания",
        "3": "3% шанс потери сознания",
        "4": "4% шанс потери сознания",
        "5": "5% шанс потери сознания",
        "6": "6% шанс потери сознания",
        "7": "7% шанс потери сознания",
        "8": "8% шанс потери сознания",
        "9": "9% шанс потери сознания",
        "10": "10% шанс потери сознания"
      }
    },
    "napalmEnabled": {
      "key": "napalmEnabled",
      "category": "AIBalance",
      "categoryTitle": "Баланс вражеского ИИ",
      "title": "Включить бомбардировки напалмом для ИИ",
      "description": "Включает или отключает использование ИИ напалмоподобного оружия; может повысить разрушения и нагрузку на производительность.",
      "technicalTerm": "napalmEnabled ($STR_params_napalmEnabled)",
      "defaultValue": 1,
      "defaultLabel": "Да",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "allowUnfairSupports": {
      "key": "allowUnfairSupports",
      "category": "AIBalance",
      "categoryTitle": "Баланс вражеского ИИ",
      "title": "Разрешить использование противником несправедливых (несбалансированных) вариантов поддержки",
      "description": "Включает/отключает возможность вызова несправедливой поддержки противником; включение может непредсказуемо повысить сложность.",
      "technicalTerm": "allowUnfairSupports ($STR_params_allowUnfairSupports)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "allowFuturisticSupports": {
      "key": "allowFuturisticSupports",
      "category": "AIBalance",
      "categoryTitle": "Баланс вражеского ИИ",
      "title": "Разрешить использование противником футуристичной поддержки",
      "description": "Разрешить или запретить использование футуристичных опций поддержки противником; включение может добавить мощные вызовы поддержки для ИИ.",
      "technicalTerm": "allowFuturisticSupports ($STR_params_allowFuturisticSupports)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "allowFuturisticUnfairSupports": {
      "key": "allowFuturisticUnfairSupports",
      "category": "AIBalance",
      "categoryTitle": "Баланс вражеского ИИ",
      "title": "Разрешить использование противником футуристичной-несправедливой (несбалансированной) поддержки",
      "description": "Разрешает очень мощные и потенциально несбалансированные футуристичные поддержки у врага; используйте с осторожностью.",
      "technicalTerm": "allowFuturisticUnfairSupports ($STR_params_allowFuturisticUnfairSupports)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "A3A_UAVSpawnChance": {
      "key": "A3A_UAVSpawnChance",
      "category": "AIBalance",
      "categoryTitle": "Баланс вражеского ИИ",
      "title": "Шанс появления БПЛА на аэродромах",
      "description": "Настраивает шанс появления БПЛА на вражеских аэродромах, чем выше шанс, тем реже будут появлятся другие виды самолётов",
      "technicalTerm": "A3A_UAVSpawnChance ($STR_params_UAVSpawnChance)",
      "defaultValue": 20,
      "defaultLabel": "20%",
      "values": [
        0,
        10,
        20,
        30,
        50,
        100,
        200
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет (отключено)",
          "rawText": "0"
        },
        {
          "value": 10,
          "label": "10%",
          "rawText": "10%"
        },
        {
          "value": 20,
          "label": "20%",
          "rawText": "20%"
        },
        {
          "value": 30,
          "label": "30%",
          "rawText": "30%"
        },
        {
          "value": 50,
          "label": "50%",
          "rawText": "50%"
        },
        {
          "value": 100,
          "label": "100%",
          "rawText": "100%"
        },
        {
          "value": 200,
          "label": "200%",
          "rawText": "200%"
        }
      ],
      "optionsByValue": {
        "0": "Нет (отключено)",
        "10": "10%",
        "20": "20%",
        "30": "30%",
        "50": "50%",
        "100": "100%",
        "200": "200%"
      }
    },
    "distanceMission": {
      "key": "distanceMission",
      "category": "AIBalance",
      "categoryTitle": "Баланс вражеского ИИ",
      "title": "Максимальная дистанция генерации миссий",
      "description": "Предельное расстояние от текущего штаба (в метрах), на котором могут появляться процедурные задания.",
      "technicalTerm": "distanceMission (метры)",
      "defaultValue": 3000,
      "defaultLabel": "3000 м (3 км)",
      "values": [
        2000,
        3000,
        4000,
        6000,
        8000,
        10000,
        12000
      ],
      "options": [
        {
          "value": 2000,
          "label": "2000 м (2 км)",
          "rawText": "2000"
        },
        {
          "value": 3000,
          "label": "3000 м (3 км)",
          "rawText": "3000"
        },
        {
          "value": 4000,
          "label": "4000 м (4 км)",
          "rawText": "4000"
        },
        {
          "value": 6000,
          "label": "6000 м (6 км)",
          "rawText": "6000"
        },
        {
          "value": 8000,
          "label": "8000 м (8 км)",
          "rawText": "8000"
        },
        {
          "value": 10000,
          "label": "10000 м (10 км)",
          "rawText": "10000"
        },
        {
          "value": 12000,
          "label": "12000 м (12 км)",
          "rawText": "12000"
        }
      ],
      "optionsByValue": {
        "2000": "2000 м (2 км)",
        "3000": "3000 м (3 км)",
        "4000": "4000 м (4 км)",
        "6000": "6000 м (6 км)",
        "8000": "8000 м (8 км)",
        "10000": "10000 м (10 км)",
        "12000": "12000 м (12 км)"
      }
    },
    "A3U_enableVehiclesForAI": {
      "key": "A3U_enableVehiclesForAI",
      "category": "AIBalance",
      "categoryTitle": "Баланс вражеского ИИ",
      "title": "По умолчанию разрешить ИИ управлять турелями и орудиями техники, оставленной рядом с дружественными маркерами",
      "description": "По умолчанию разрешить ИИ повстанцев садиться на места командира и стрелка в технике, оставленной рядом с дружественными маркерами. Обратите внимание, что игроки всё ещё могут запретить или разрешить ИИ использование отдельной техники через действие на ней.",
      "technicalTerm": "A3U_enableVehiclesForAI ($STR_params_enableVehiclesForAI)",
      "defaultValue": 1,
      "defaultLabel": "Да",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "playerMarkersEnabled": {
      "key": "playerMarkersEnabled",
      "category": "MiscBalance",
      "categoryTitle": "Общий баланс игры",
      "title": "Включить метки на дружественных игроках",
      "description": "При включении дружественные игроки будут отображаться на карте (требуется рация).",
      "technicalTerm": "playerMarkersEnabled ($STR_params_server_friendlymarkers_title)",
      "defaultValue": 1,
      "defaultLabel": "Да",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "hideEnemyMarkers": {
      "key": "hideEnemyMarkers",
      "category": "MiscBalance",
      "categoryTitle": "Общий баланс игры",
      "title": "Спрятать маркеры вражеских баз",
      "description": "Местоположения вражеских зон (форпосты, ресурсы, фабрики, военные базы, морские порты и аэропорты) по умолчанию не отображаются на карте. Они могут быть обнаружены лично, с помощью разведывательных самолетов повстанцев или путем сбора разведданных.",
      "technicalTerm": "hideEnemyMarkers ($STR_A3AU_hide_enemy_markers)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "hideEnemyMarkersReconPlaneDistance": {
      "key": "hideEnemyMarkersReconPlaneDistance",
      "category": "MiscBalance",
      "categoryTitle": "Общий баланс игры",
      "title": "Дистанция открытия маркеров самолётом разведки",
      "description": "Радиус (в метрах) вокруг разведывательного самолета повстанцев, в пределах которого будут обнаружены вражеские зоны.",
      "technicalTerm": "hideEnemyMarkersReconPlaneDistance ($STR_A3AU_hide_enemy_markers_recon_plane_distance)",
      "defaultValue": 500,
      "defaultLabel": "500 м",
      "values": [
        100,
        300,
        500,
        1000,
        1500,
        2000
      ],
      "options": [
        {
          "value": 100,
          "label": "100 м",
          "rawText": "100"
        },
        {
          "value": 300,
          "label": "300 м",
          "rawText": "300"
        },
        {
          "value": 500,
          "label": "500 м",
          "rawText": "500"
        },
        {
          "value": 1000,
          "label": "1000 м (1.0 км)",
          "rawText": "1000"
        },
        {
          "value": 1500,
          "label": "1500 м (1.5 км)",
          "rawText": "1500"
        },
        {
          "value": 2000,
          "label": "2000 м (2.0 км)",
          "rawText": "2000"
        }
      ],
      "optionsByValue": {
        "100": "100 м",
        "300": "300 м",
        "500": "500 м",
        "1000": "1000 м (1.0 км)",
        "1500": "1500 м (1.5 км)",
        "2000": "2000 м (2.0 км)"
      }
    },
    "playerIcons": {
      "key": "playerIcons",
      "category": "MiscBalance",
      "categoryTitle": "Общий баланс игры",
      "title": "Показывать 3D-иконки над игроками, которым требуется медицинская помощь?",
      "description": "Включает 3D-иконки над тяжелораненными игроками для облегчения поиска и реанимации.",
      "technicalTerm": "playerIcons ($STR_params_playerIcons)",
      "defaultValue": 1,
      "defaultLabel": "Да",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "loadoutArsenalDefaultOverride": {
      "key": "loadoutArsenalDefaultOverride",
      "category": "MiscBalance",
      "categoryTitle": "Общий баланс игры",
      "title": "По умолчанию сохранять все вкладки в пользовательском арсенале снаряжения ИИ",
      "description": "Если включено, будет сохранено старое поведение пользовательских снаряжений: при сохранении набора будут сохраняться все предметы, если они явно не исключены. Если отключено, будут сохраняться только предметы из вкладок, специально включённых для сохранения. Предметы в несохранённых вкладках будут рандомизированы.",
      "technicalTerm": "loadoutArsenalDefaultOverride ($STR_params_loadoutArsenalDefaultOverride)",
      "defaultValue": 1,
      "defaultLabel": "Да",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "limitWeaponsByUnitType": {
      "key": "limitWeaponsByUnitType",
      "category": "MiscBalance",
      "categoryTitle": "Общий баланс игры",
      "title": "Ограничение выбора оружия для ИИ по типу бойцов",
      "description": "При включении создание комплектов снаряжения для ИИ-бойцов повстанцев будет ограничено в зависимости от типа бойца. Например, только пулемётчики могут быть снабжены пулемётами, и только специалисты ПВО могут снаряжаться ракетными системами ПВО. При отключении любой ИИ может быть снабжен любым оружием в соответствии с параметрами разблокировки.",
      "technicalTerm": "limitWeaponsByUnitType ($STR_params_limitWeaponsByUnitType)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "disableTrader": {
      "key": "disableTrader",
      "category": "BlackMarket",
      "categoryTitle": "Чёрный рынок",
      "title": "Отключить торговца оружием",
      "description": "Отключить торговца оружием",
      "technicalTerm": "disableTrader ($STR_A3AU_disable_trader)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "vanillaArmsDealer": {
      "key": "vanillaArmsDealer",
      "category": "BlackMarket",
      "categoryTitle": "Чёрный рынок",
      "title": "Добавить ванильное оружие/снаряжение/технику в ассортимент торговца оружием",
      "description": "Оружие и другое снаряжение из базовой игры по умолчанию не включается в инвентарь торговца оружием при игре с не-ванильными фракциями. Включите эту настройку, чтобы включить ванильное снаряжение независимо от используемых фракций.",
      "technicalTerm": "vanillaArmsDealer ($STR_A3AU_vanilla_weapons_in_arms_dealer)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "blackMarketIgnoreRequirements": {
      "key": "blackMarketIgnoreRequirements",
      "category": "BlackMarket",
      "categoryTitle": "Чёрный рынок",
      "title": "Игнорировать условия разблокировки техники на чёрном рынке",
      "description": "При включении чёрный рынок игнорирует требования разблокировки для техники, позволяя покупать их независимо от уровня войны или зон, контролируемых повстанцами.",
      "technicalTerm": "blackMarketIgnoreRequirements ($STR_params_blackMarketIgnoreRequirements)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "A3U_blackMarketDiscountVehicle": {
      "key": "A3U_blackMarketDiscountVehicle",
      "category": "BlackMarket",
      "categoryTitle": "Чёрный рынок",
      "title": "Скидка на технику на чёрном рынке",
      "description": "Устанавливает процент скидки на технику на черном рынке; более высокие значения снижают стоимость покупки.",
      "technicalTerm": "A3U_blackMarketDiscountVehicle ($STR_params_blackMarketDiscountVehicle)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        1,
        2,
        3,
        4,
        5,
        6,
        7,
        8,
        9
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "1% скидка",
          "rawText": "10%"
        },
        {
          "value": 2,
          "label": "2% скидка",
          "rawText": "20%"
        },
        {
          "value": 3,
          "label": "3% скидка",
          "rawText": "30%"
        },
        {
          "value": 4,
          "label": "4% скидка",
          "rawText": "40%"
        },
        {
          "value": 5,
          "label": "5% скидка",
          "rawText": "50%"
        },
        {
          "value": 6,
          "label": "6% скидка",
          "rawText": "60%"
        },
        {
          "value": 7,
          "label": "7% скидка",
          "rawText": "70%"
        },
        {
          "value": 8,
          "label": "8% скидка",
          "rawText": "80%"
        },
        {
          "value": 9,
          "label": "9% скидка",
          "rawText": "90%"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "1% скидка",
        "2": "2% скидка",
        "3": "3% скидка",
        "4": "4% скидка",
        "5": "5% скидка",
        "6": "6% скидка",
        "7": "7% скидка",
        "8": "8% скидка",
        "9": "9% скидка"
      }
    },
    "A3U_blackMarketDiscountWeapon": {
      "key": "A3U_blackMarketDiscountWeapon",
      "category": "BlackMarket",
      "categoryTitle": "Чёрный рынок",
      "title": "Скидка на оружие и экипировку на чёрном рынке",
      "description": "Устанавливает процент скидки на оружие и экипировку на черном рынке; более высокие значения снижают стоимость покупки.",
      "technicalTerm": "A3U_blackMarketDiscountWeapon ($STR_params_blackMarketDiscountWeapon)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        1,
        2,
        3,
        4,
        5,
        6,
        7,
        8,
        9
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "1% скидка",
          "rawText": "10%"
        },
        {
          "value": 2,
          "label": "2% скидка",
          "rawText": "20%"
        },
        {
          "value": 3,
          "label": "3% скидка",
          "rawText": "30%"
        },
        {
          "value": 4,
          "label": "4% скидка",
          "rawText": "40%"
        },
        {
          "value": 5,
          "label": "5% скидка",
          "rawText": "50%"
        },
        {
          "value": 6,
          "label": "6% скидка",
          "rawText": "60%"
        },
        {
          "value": 7,
          "label": "7% скидка",
          "rawText": "70%"
        },
        {
          "value": 8,
          "label": "8% скидка",
          "rawText": "80%"
        },
        {
          "value": 9,
          "label": "9% скидка",
          "rawText": "90%"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "1% скидка",
        "2": "2% скидка",
        "3": "3% скидка",
        "4": "4% скидка",
        "5": "5% скидка",
        "6": "6% скидка",
        "7": "7% скидка",
        "8": "8% скидка",
        "9": "9% скидка"
      }
    },
    "A3A_builderPermissions": {
      "key": "A3A_builderPermissions",
      "category": "Builder",
      "categoryTitle": "Строительство базы",
      "title": "Классы игроков, которым разрешено использовать систему строительства",
      "description": "Определяет, какие роли игроков могут использовать инструменты строителя и размещать сооружения.",
      "technicalTerm": "A3A_builderPermissions ($STR_params_builderPermissions)",
      "defaultValue": 3,
      "defaultLabel": "И те, и другие (Both)",
      "values": [
        1,
        2,
        3
      ],
      "options": [
        {
          "value": 1,
          "label": "Командиры отделений (Team leaders)",
          "rawText": "Team leaders"
        },
        {
          "value": 2,
          "label": "Инженеры (Engineers)",
          "rawText": "Engineers"
        },
        {
          "value": 3,
          "label": "И те, и другие (Both)",
          "rawText": "Both"
        }
      ],
      "optionsByValue": {
        "1": "Командиры отделений (Team leaders)",
        "2": "Инженеры (Engineers)",
        "3": "И те, и другие (Both)"
      }
    },
    "A3A_builderLimit": {
      "key": "A3A_builderLimit",
      "category": "Builder",
      "categoryTitle": "Строительство базы",
      "title": "Лимит возводимых построек на базу",
      "description": "Максимальное количество оборонительных сооружений и укреплений, которые повстанцы могут построить.",
      "technicalTerm": "A3A_builderLimit ($STR_params_builderLimit)",
      "defaultValue": 300,
      "defaultLabel": "300 объектов",
      "values": [
        100,
        200,
        300,
        400,
        500,
        600,
        800,
        900,
        1000,
        -1
      ],
      "options": [
        {
          "value": 100,
          "label": "100 объектов",
          "rawText": "100"
        },
        {
          "value": 200,
          "label": "200 объектов",
          "rawText": "200"
        },
        {
          "value": 300,
          "label": "300 объектов",
          "rawText": "300"
        },
        {
          "value": 400,
          "label": "400 объектов",
          "rawText": "400"
        },
        {
          "value": 500,
          "label": "500 объектов",
          "rawText": "500"
        },
        {
          "value": 600,
          "label": "600 объектов",
          "rawText": "600"
        },
        {
          "value": 800,
          "label": "800 объектов",
          "rawText": "800"
        },
        {
          "value": 900,
          "label": "Без ограничений (Basically Infinite)",
          "rawText": "900"
        },
        {
          "value": 1000,
          "label": "Без ограничений (Basically Infinite)",
          "rawText": "1000"
        },
        {
          "value": -1,
          "label": "Отключено",
          "rawText": "Basically Infinite"
        }
      ],
      "optionsByValue": {
        "100": "100 объектов",
        "200": "200 объектов",
        "300": "300 объектов",
        "400": "400 объектов",
        "500": "500 объектов",
        "600": "600 объектов",
        "800": "800 объектов",
        "900": "Без ограничений (Basically Infinite)",
        "1000": "Без ограничений (Basically Infinite)",
        "-1": "Отключено"
      }
    },
    "A3A_builderBuildTime": {
      "key": "A3A_builderBuildTime",
      "category": "Builder",
      "categoryTitle": "Строительство базы",
      "title": "Скорость строительства сооружений",
      "description": "Множитель времени на возведение одного объекта (меньше — быстрее; 0 — мгновенно).",
      "technicalTerm": "A3A_builderBuildTime ($STR_params_builderBuildTime)",
      "defaultValue": 5,
      "defaultLabel": "5x (20% скорости)",
      "values": [
        0,
        4,
        5,
        6,
        7,
        8,
        9,
        10
      ],
      "options": [
        {
          "value": 0,
          "label": "Мгновенно (Instant / отладка)",
          "rawText": "DEBUG (Instant)"
        },
        {
          "value": 4,
          "label": "4x (25% скорости)",
          "rawText": "0.4x"
        },
        {
          "value": 5,
          "label": "5x (20% скорости)",
          "rawText": "0.5x"
        },
        {
          "value": 6,
          "label": "6x (17% скорости)",
          "rawText": "0.6x"
        },
        {
          "value": 7,
          "label": "7x (14% скорости)",
          "rawText": "0.7x"
        },
        {
          "value": 8,
          "label": "8x (13% скорости)",
          "rawText": "0.8x"
        },
        {
          "value": 9,
          "label": "9x (11% скорости)",
          "rawText": "0.9x"
        },
        {
          "value": 10,
          "label": "10x (10% скорости)",
          "rawText": "1.0x"
        }
      ],
      "optionsByValue": {
        "0": "Мгновенно (Instant / отладка)",
        "4": "4x (25% скорости)",
        "5": "5x (20% скорости)",
        "6": "6x (17% скорости)",
        "7": "7x (14% скорости)",
        "8": "8x (13% скорости)",
        "9": "9x (11% скорости)",
        "10": "10x (10% скорости)"
      }
    },
    "A3A_builderAllowRoads": {
      "key": "A3A_builderAllowRoads",
      "category": "Builder",
      "categoryTitle": "Строительство базы",
      "title": "Включить строительство на дорогах",
      "description": "Включает возможность размещать и сохранять сооружения на дорогах.",
      "technicalTerm": "A3A_builderAllowRoads ($STR_params_builderAllowRoads)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "A3U_HelipadTerrainSmoothing": {
      "key": "A3U_HelipadTerrainSmoothing",
      "category": "Builder",
      "categoryTitle": "Строительство базы",
      "title": "Включить сглаживание рельефа под вертолётные площадки",
      "description": "При включении размещение вертолётной площадки в системе строительства будет выравнивать и удалять растительность с местности для более безопасной позиции взлёта и приземления.",
      "technicalTerm": "A3U_HelipadTerrainSmoothing ($STR_params_helipadTerrainSmoothing)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "saveZeusBuildings": {
      "key": "saveZeusBuildings",
      "category": "Builder",
      "categoryTitle": "Строительство базы",
      "title": "Постоянное сохранение для построек, размещенных через Zeus",
      "description": "Если включено, сооружения, размещенные через Zeus, сохраняются между сессиями.",
      "technicalTerm": "saveZeusBuildings ($STR_params_saveZeusBuildings)",
      "defaultValue": 1,
      "defaultLabel": "Да",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "maxConstructions": {
      "key": "maxConstructions",
      "category": "Builder",
      "categoryTitle": "Строительство базы",
      "title": "Максимальное количество сохраняемых сооружений",
      "description": "Максимально допустимое количество постоянных конструкций; более высокие лимиты увеличивают сложность базы, но могут влиять на производительность.",
      "technicalTerm": "maxConstructions ($STR_params_maxConstructions)",
      "defaultValue": 100,
      "defaultLabel": "100",
      "values": [
        0,
        50,
        100,
        250,
        300
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет (отключено)",
          "rawText": "0"
        },
        {
          "value": 50,
          "label": "50",
          "rawText": "50"
        },
        {
          "value": 100,
          "label": "100",
          "rawText": "100"
        },
        {
          "value": 250,
          "label": "250",
          "rawText": "250"
        },
        {
          "value": 300,
          "label": "300",
          "rawText": "300"
        }
      ],
      "optionsByValue": {
        "0": "Нет (отключено)",
        "50": "50",
        "100": "100",
        "250": "250",
        "300": "300"
      }
    },
    "minWeaps": {
      "key": "minWeaps",
      "category": "Unlocks",
      "categoryTitle": "Разблокировка арсенала",
      "title": "Порог трофеев для разблокировки в арсенале",
      "description": "Сколько единиц одного предмета (оружия, брони, патронов) нужно доставить в ящик, чтобы он стал бесконечным.",
      "technicalTerm": "minWeaps ($STR_params_min_weaps)",
      "defaultValue": 25,
      "defaultLabel": "25 шт. для разблокировки",
      "values": [
        10,
        15,
        20,
        25,
        30,
        35,
        40,
        45,
        50,
        100,
        200,
        500,
        -1
      ],
      "options": [
        {
          "value": 10,
          "label": "10 шт. для разблокировки",
          "rawText": "10"
        },
        {
          "value": 15,
          "label": "15 шт. для разблокировки",
          "rawText": "15"
        },
        {
          "value": 20,
          "label": "20 шт. для разблокировки",
          "rawText": "20"
        },
        {
          "value": 25,
          "label": "25 шт. для разблокировки",
          "rawText": "25"
        },
        {
          "value": 30,
          "label": "30 шт. для разблокировки",
          "rawText": "30"
        },
        {
          "value": 35,
          "label": "35 шт. для разблокировки",
          "rawText": "35"
        },
        {
          "value": 40,
          "label": "40 шт. для разблокировки",
          "rawText": "40"
        },
        {
          "value": 45,
          "label": "45 шт. для разблокировки",
          "rawText": "45"
        },
        {
          "value": 50,
          "label": "50 шт. для разблокировки",
          "rawText": "50"
        },
        {
          "value": 100,
          "label": "100 шт. для разблокировки",
          "rawText": "100"
        },
        {
          "value": 200,
          "label": "200 шт. для разблокировки",
          "rawText": "200"
        },
        {
          "value": 500,
          "label": "500 шт. для разблокировки",
          "rawText": "500"
        },
        {
          "value": -1,
          "label": "Разблокировка отсутствует",
          "rawText": "$STR_params_server_unlock_no_unlocks"
        }
      ],
      "optionsByValue": {
        "10": "10 шт. для разблокировки",
        "15": "15 шт. для разблокировки",
        "20": "20 шт. для разблокировки",
        "25": "25 шт. для разблокировки",
        "30": "30 шт. для разблокировки",
        "35": "35 шт. для разблокировки",
        "40": "40 шт. для разблокировки",
        "45": "45 шт. для разблокировки",
        "50": "50 шт. для разблокировки",
        "100": "100 шт. для разблокировки",
        "200": "200 шт. для разблокировки",
        "500": "500 шт. для разблокировки",
        "-1": "Разблокировка отсутствует"
      }
    },
    "A3A_guestItemLimit": {
      "key": "A3A_guestItemLimit",
      "category": "Unlocks",
      "categoryTitle": "Разблокировка арсенала",
      "title": "Ограничение предметов арсенала для гостей и ИИ",
      "description": "Минимальное количество разблокированных предметов, необходимое перед тем, как гости и боты получат к ним доступ.",
      "technicalTerm": "A3A_guestItemLimit ($STR_params_guest_item_limit)",
      "defaultValue": 25,
      "defaultLabel": "25 шт.",
      "values": [
        0,
        10,
        15,
        25,
        40
      ],
      "options": [
        {
          "value": 0,
          "label": "Без ограничений",
          "rawText": "$STR_params_A3A_no_limit"
        },
        {
          "value": 10,
          "label": "10 шт.",
          "rawText": "10"
        },
        {
          "value": 15,
          "label": "15 шт.",
          "rawText": "15"
        },
        {
          "value": 25,
          "label": "25 шт.",
          "rawText": "25"
        },
        {
          "value": 40,
          "label": "40 шт.",
          "rawText": "40"
        }
      ],
      "optionsByValue": {
        "0": "Без ограничений",
        "10": "10 шт.",
        "15": "15 шт.",
        "25": "25 шт.",
        "40": "40 шт."
      }
    },
    "unlockedUnlimitedAmmo": {
      "key": "unlockedUnlimitedAmmo",
      "category": "Unlocks",
      "categoryTitle": "Разблокировка арсенала",
      "title": "Разблокировка оружия также автоматически разблокирует основные боеприпасы",
      "description": "При включении разблокировка оружия также разблокирует его основные боеприпасы (например, стандартный магазин или пулемётную ленту).",
      "technicalTerm": "unlockedUnlimitedAmmo ($STR_params_unlockedUnlimitedAmmo)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        1,
        0
      ],
      "options": [
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        },
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "allowGuidedLaunchers": {
      "key": "allowGuidedLaunchers",
      "category": "Unlocks",
      "categoryTitle": "Разблокировка арсенала",
      "title": "Разрешить разблокировку управляемых пусковых установок",
      "description": "Включить возможность разблокировки пусковых установок управляемых ракет.",
      "technicalTerm": "allowGuidedLaunchers ($STR_params_allowGuidedLaunchers)",
      "defaultValue": 1,
      "defaultLabel": "Да",
      "values": [
        1,
        0
      ],
      "options": [
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        },
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "allowUnlockedExplosives": {
      "key": "allowUnlockedExplosives",
      "category": "Unlocks",
      "categoryTitle": "Разблокировка арсенала",
      "title": "Разрешить разблокировку взрывчатки",
      "description": "Включить возможность разблокировки устанавливаемой взрывчатки.",
      "technicalTerm": "allowUnlockedExplosives ($STR_params_allowUnlockedExplosives)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        1,
        0
      ],
      "options": [
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        },
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "allowUnlockedTNVG": {
      "key": "allowUnlockedTNVG",
      "category": "Unlocks",
      "categoryTitle": "Разблокировка арсенала",
      "title": "Разрешить разблокировку TNVG/ENVG",
      "description": "Включить возможность разблокировки усовершенствованных приборов ночного видения / тепловизионных устройств.",
      "technicalTerm": "allowUnlockedTNVG ($STR_params_allowUnlockedTNVG)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        1,
        0
      ],
      "options": [
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        },
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "cosmeticsEnabled": {
      "key": "cosmeticsEnabled",
      "category": "Unlocks",
      "categoryTitle": "Разблокировка арсенала",
      "title": "Добавить косметические предметы",
      "description": "Включить или отключить косметические головные уборы (очки, маски и т.д.) для появления в ящиках или случайного появления в игре. Полезно при игре с модами, которые не должны иметь современную головную одежду (например, OPTRE, Star Wars и т.д.).",
      "technicalTerm": "cosmeticsEnabled ($STR_A3AU_cosmetics)",
      "defaultValue": 1,
      "defaultLabel": "Да",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "lootCratesEnabled": {
      "key": "lootCratesEnabled",
      "category": "Crates",
      "categoryTitle": "Лут и содержимое ящиков",
      "title": "Включить ящики-сборщики добычи и вызов вертолёта-сборщика добычи",
      "description": "При включении повстанцы могут приобретать ящики для сбора добычи, которые собирают всё трофейное оружие и экипировку в радиусе действия ящика. Кроме того, Командир повстанцев может использовать очки поддержки, чтобы вызвать вертолёт, который соберёт всю добычу в большом радиусе и сложит её в ящик.",
      "technicalTerm": "lootCratesEnabled ($STR_params_lootCrateHeli)",
      "defaultValue": 1,
      "defaultLabel": "Да",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "lootCrateDistance": {
      "key": "lootCrateDistance",
      "category": "Crates",
      "categoryTitle": "Лут и содержимое ящиков",
      "title": "Радиус сбора предметов у ящика-сборщика добычи",
      "description": "Максимальный радиус сбора добычи через ящик для сбора добычи; большие расстояния позволяют удалённый сбор, но могут нарушить баланс игры.",
      "technicalTerm": "lootCrateDistance ($STR_params_lootCrateDistance)",
      "defaultValue": 50,
      "defaultLabel": "50 м",
      "values": [
        10,
        25,
        50,
        75,
        100,
        200,
        300,
        400
      ],
      "options": [
        {
          "value": 10,
          "label": "10 м",
          "rawText": "10"
        },
        {
          "value": 25,
          "label": "25 м",
          "rawText": "25"
        },
        {
          "value": 50,
          "label": "50 м",
          "rawText": "50"
        },
        {
          "value": 75,
          "label": "75 м",
          "rawText": "75"
        },
        {
          "value": 100,
          "label": "100 м",
          "rawText": "100"
        },
        {
          "value": 200,
          "label": "200 м",
          "rawText": "200"
        },
        {
          "value": 300,
          "label": "300 м",
          "rawText": "300"
        },
        {
          "value": 400,
          "label": "400 м",
          "rawText": "400"
        }
      ],
      "optionsByValue": {
        "10": "10 м",
        "25": "25 м",
        "50": "50 м",
        "75": "75 м",
        "100": "100 м",
        "200": "200 м",
        "300": "300 м",
        "400": "400 м"
      }
    },
    "lootCratePrice": {
      "key": "lootCratePrice",
      "category": "Crates",
      "categoryTitle": "Лут и содержимое ящиков",
      "title": "Стоимость ящика-сборщика добычи",
      "description": "Стоимость покупки ящика для сбора добычи; влияет на экономику и частоту использования ящика.",
      "technicalTerm": "lootCratePrice ($STR_params_lootCratePrice)",
      "defaultValue": 100,
      "defaultLabel": "$100",
      "values": [
        100,
        200,
        300,
        400,
        500
      ],
      "options": [
        {
          "value": 100,
          "label": "$100",
          "rawText": "100"
        },
        {
          "value": 200,
          "label": "$200",
          "rawText": "200"
        },
        {
          "value": 300,
          "label": "$300",
          "rawText": "300"
        },
        {
          "value": 400,
          "label": "$400",
          "rawText": "400"
        },
        {
          "value": 500,
          "label": "$500",
          "rawText": "500"
        }
      ],
      "optionsByValue": {
        "100": "$100",
        "200": "$200",
        "300": "$300",
        "400": "$400",
        "500": "$500"
      }
    },
    "lootCrateUnlockedItems": {
      "key": "lootCrateUnlockedItems",
      "category": "Crates",
      "categoryTitle": "Лут и содержимое ящиков",
      "title": "Ящика-сборщик добычи игнорирует разблокированные предметы",
      "description": "При отключении ящики для сбора добычи не будут собирать вооружение и экипировку, которые уже разблокированы в арсенале повстанцев.",
      "technicalTerm": "lootCrateUnlockedItems ($STR_params_lootCrateUnlockedItems)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "crateWepTypeMax": {
      "key": "crateWepTypeMax",
      "category": "Crates",
      "categoryTitle": "Лут и содержимое ящиков",
      "title": "Максимальное количество типов оружия в ящиках",
      "description": "Максимальное количество различных типов оружия в одном ящике.",
      "technicalTerm": "crateWepTypeMax ($STR_params_crateWepTypeMax)",
      "defaultValue": 8,
      "defaultLabel": "9 типов",
      "values": [
        0,
        2,
        4,
        6,
        8,
        12,
        16
      ],
      "options": [
        {
          "value": 0,
          "label": "1 тип",
          "rawText": "1"
        },
        {
          "value": 2,
          "label": "3 типа",
          "rawText": "3"
        },
        {
          "value": 4,
          "label": "5 типов",
          "rawText": "5"
        },
        {
          "value": 6,
          "label": "7 типов",
          "rawText": "7"
        },
        {
          "value": 8,
          "label": "9 типов",
          "rawText": "9"
        },
        {
          "value": 12,
          "label": "13 типов",
          "rawText": "13"
        },
        {
          "value": 16,
          "label": "17 типов",
          "rawText": "17"
        }
      ],
      "optionsByValue": {
        "0": "1 тип",
        "2": "3 типа",
        "4": "5 типов",
        "6": "7 типов",
        "8": "9 типов",
        "12": "13 типов",
        "16": "17 типов"
      }
    },
    "crateWepNumMax": {
      "key": "crateWepNumMax",
      "category": "Crates",
      "categoryTitle": "Лут и содержимое ящиков",
      "title": "Максимальное количество оружия в ящиках",
      "description": "Максимальное общее количество оружия, которое можно найти в одном ящике.",
      "technicalTerm": "crateWepNumMax ($STR_params_crateWepNumMax)",
      "defaultValue": 8,
      "defaultLabel": "8 шт.",
      "values": [
        0,
        1,
        3,
        5,
        8,
        10,
        15
      ],
      "options": [
        {
          "value": 0,
          "label": "Отсутствует",
          "rawText": "$STR_params_civ_traffic_none"
        },
        {
          "value": 1,
          "label": "Да (включено)",
          "rawText": "1"
        },
        {
          "value": 3,
          "label": "3 шт.",
          "rawText": "3"
        },
        {
          "value": 5,
          "label": "5 шт.",
          "rawText": "5"
        },
        {
          "value": 8,
          "label": "8 шт.",
          "rawText": "8"
        },
        {
          "value": 10,
          "label": "10 шт.",
          "rawText": "10"
        },
        {
          "value": 15,
          "label": "15 шт.",
          "rawText": "15"
        }
      ],
      "optionsByValue": {
        "0": "Отсутствует",
        "1": "Да (включено)",
        "3": "3 шт.",
        "5": "5 шт.",
        "8": "8 шт.",
        "10": "10 шт.",
        "15": "15 шт."
      }
    },
    "crateItemTypeMax": {
      "key": "crateItemTypeMax",
      "category": "Crates",
      "categoryTitle": "Лут и содержимое ящиков",
      "title": "Максимальное количество типов предметов в ящиках",
      "description": "Максимальное количество различных типов предметов в ящике (например, аксессуаров, расходников).",
      "technicalTerm": "crateItemTypeMax ($STR_params_crateItemTypeMax)",
      "defaultValue": 4,
      "defaultLabel": "5 типов",
      "values": [
        0,
        2,
        4,
        9
      ],
      "options": [
        {
          "value": 0,
          "label": "1 тип",
          "rawText": "1"
        },
        {
          "value": 2,
          "label": "3 типа",
          "rawText": "3"
        },
        {
          "value": 4,
          "label": "5 типов",
          "rawText": "5"
        },
        {
          "value": 9,
          "label": "10 типов",
          "rawText": "10"
        }
      ],
      "optionsByValue": {
        "0": "1 тип",
        "2": "3 типа",
        "4": "5 типов",
        "9": "10 типов"
      }
    },
    "crateItemNumMax": {
      "key": "crateItemNumMax",
      "category": "Crates",
      "categoryTitle": "Лут и содержимое ящиков",
      "title": "Максимальное количество предметов в ящиках",
      "description": "Максимальное количество неоружейных предметов в ящике; влияет на обилие предметов.",
      "technicalTerm": "crateItemNumMax ($STR_params_crateItemNumMax)",
      "defaultValue": 5,
      "defaultLabel": "5 шт.",
      "values": [
        0,
        1,
        3,
        5,
        10,
        15
      ],
      "options": [
        {
          "value": 0,
          "label": "Отсутствует",
          "rawText": "$STR_params_civ_traffic_none"
        },
        {
          "value": 1,
          "label": "Да (включено)",
          "rawText": "1"
        },
        {
          "value": 3,
          "label": "3 шт.",
          "rawText": "3"
        },
        {
          "value": 5,
          "label": "5 шт.",
          "rawText": "5"
        },
        {
          "value": 10,
          "label": "10 шт.",
          "rawText": "10"
        },
        {
          "value": 15,
          "label": "15 шт.",
          "rawText": "15"
        }
      ],
      "optionsByValue": {
        "0": "Отсутствует",
        "1": "Да (включено)",
        "3": "3 шт.",
        "5": "5 шт.",
        "10": "10 шт.",
        "15": "15 шт."
      }
    },
    "crateAmmoTypeMax": {
      "key": "crateAmmoTypeMax",
      "category": "Crates",
      "categoryTitle": "Лут и содержимое ящиков",
      "title": "Максимальное количество типов боеприпасов в ящиках",
      "description": "Максимальное количество различных типов боеприпасов в ящике.",
      "technicalTerm": "crateAmmoTypeMax ($STR_params_crateAmmoTypeMax)",
      "defaultValue": 6,
      "defaultLabel": "7 типов",
      "values": [
        0,
        2,
        4,
        6,
        9,
        14,
        19
      ],
      "options": [
        {
          "value": 0,
          "label": "1 тип",
          "rawText": "1"
        },
        {
          "value": 2,
          "label": "3 типа",
          "rawText": "3"
        },
        {
          "value": 4,
          "label": "5 типов",
          "rawText": "5"
        },
        {
          "value": 6,
          "label": "7 типов",
          "rawText": "7"
        },
        {
          "value": 9,
          "label": "10 типов",
          "rawText": "10"
        },
        {
          "value": 14,
          "label": "15 типов",
          "rawText": "15"
        },
        {
          "value": 19,
          "label": "20 типов",
          "rawText": "20"
        }
      ],
      "optionsByValue": {
        "0": "1 тип",
        "2": "3 типа",
        "4": "5 типов",
        "6": "7 типов",
        "9": "10 типов",
        "14": "15 типов",
        "19": "20 типов"
      }
    },
    "crateAmmoNumMax": {
      "key": "crateAmmoNumMax",
      "category": "Crates",
      "categoryTitle": "Лут и содержимое ящиков",
      "title": "Максимальное количество боеприпасов в ящиках",
      "description": "Максимальное количество боеприпасов в ящике.",
      "technicalTerm": "crateAmmoNumMax ($STR_params_crateAmmoNumMax)",
      "defaultValue": 20,
      "defaultLabel": "20 шт.",
      "values": [
        0,
        1,
        3,
        5,
        10,
        15,
        20,
        25,
        30
      ],
      "options": [
        {
          "value": 0,
          "label": "Отсутствует",
          "rawText": "$STR_params_civ_traffic_none"
        },
        {
          "value": 1,
          "label": "Да (включено)",
          "rawText": "1"
        },
        {
          "value": 3,
          "label": "3 шт.",
          "rawText": "3"
        },
        {
          "value": 5,
          "label": "5 шт.",
          "rawText": "5"
        },
        {
          "value": 10,
          "label": "10 шт.",
          "rawText": "10"
        },
        {
          "value": 15,
          "label": "15 шт.",
          "rawText": "15"
        },
        {
          "value": 20,
          "label": "20 шт.",
          "rawText": "20"
        },
        {
          "value": 25,
          "label": "25 шт.",
          "rawText": "25"
        },
        {
          "value": 30,
          "label": "30 шт.",
          "rawText": "30"
        }
      ],
      "optionsByValue": {
        "0": "Отсутствует",
        "1": "Да (включено)",
        "3": "3 шт.",
        "5": "5 шт.",
        "10": "10 шт.",
        "15": "15 шт.",
        "20": "20 шт.",
        "25": "25 шт.",
        "30": "30 шт."
      }
    },
    "crateExplosiveTypeMax": {
      "key": "crateExplosiveTypeMax",
      "category": "Crates",
      "categoryTitle": "Лут и содержимое ящиков",
      "title": "Максимальное количество типов взрывчатки в ящиках",
      "description": "Максимальное количество типов взрывчатки в ящике.",
      "technicalTerm": "crateExplosiveTypeMax ($STR_params_crateExplosiveTypeMax)",
      "defaultValue": 4,
      "defaultLabel": "5 типов",
      "values": [
        0,
        2,
        4,
        9
      ],
      "options": [
        {
          "value": 0,
          "label": "1 тип",
          "rawText": "1"
        },
        {
          "value": 2,
          "label": "3 типа",
          "rawText": "3"
        },
        {
          "value": 4,
          "label": "5 типов",
          "rawText": "5"
        },
        {
          "value": 9,
          "label": "10 типов",
          "rawText": "10"
        }
      ],
      "optionsByValue": {
        "0": "1 тип",
        "2": "3 типа",
        "4": "5 типов",
        "9": "10 типов"
      }
    },
    "crateExplosiveNumMax": {
      "key": "crateExplosiveNumMax",
      "category": "Crates",
      "categoryTitle": "Лут и содержимое ящиков",
      "title": "Максимальное количество взрывчатки в ящиках",
      "description": "Максимальное количество взрывчатки в ящике.",
      "technicalTerm": "crateExplosiveNumMax ($STR_params_crateExplosiveNumMax)",
      "defaultValue": 5,
      "defaultLabel": "5 шт.",
      "values": [
        0,
        1,
        3,
        5,
        10,
        15
      ],
      "options": [
        {
          "value": 0,
          "label": "Отсутствует",
          "rawText": "$STR_params_civ_traffic_none"
        },
        {
          "value": 1,
          "label": "Да (включено)",
          "rawText": "1"
        },
        {
          "value": 3,
          "label": "3 шт.",
          "rawText": "3"
        },
        {
          "value": 5,
          "label": "5 шт.",
          "rawText": "5"
        },
        {
          "value": 10,
          "label": "10 шт.",
          "rawText": "10"
        },
        {
          "value": 15,
          "label": "15 шт.",
          "rawText": "15"
        }
      ],
      "optionsByValue": {
        "0": "Отсутствует",
        "1": "Да (включено)",
        "3": "3 шт.",
        "5": "5 шт.",
        "10": "10 шт.",
        "15": "15 шт."
      }
    },
    "crateAttachmentTypeMax": {
      "key": "crateAttachmentTypeMax",
      "category": "Crates",
      "categoryTitle": "Лут и содержимое ящиков",
      "title": "Максимальное количество типов аксессуаров для оружия в ящиках",
      "description": "Максимальное количество типов аттачментов в ящике.",
      "technicalTerm": "crateAttachmentTypeMax ($STR_params_crateAttachmentTypeMax)",
      "defaultValue": 6,
      "defaultLabel": "7 типов",
      "values": [
        0,
        2,
        4,
        6,
        9,
        14,
        19
      ],
      "options": [
        {
          "value": 0,
          "label": "1 тип",
          "rawText": "1"
        },
        {
          "value": 2,
          "label": "3 типа",
          "rawText": "3"
        },
        {
          "value": 4,
          "label": "5 типов",
          "rawText": "5"
        },
        {
          "value": 6,
          "label": "7 типов",
          "rawText": "7"
        },
        {
          "value": 9,
          "label": "10 типов",
          "rawText": "10"
        },
        {
          "value": 14,
          "label": "15 типов",
          "rawText": "15"
        },
        {
          "value": 19,
          "label": "20 типов",
          "rawText": "20"
        }
      ],
      "optionsByValue": {
        "0": "1 тип",
        "2": "3 типа",
        "4": "5 типов",
        "6": "7 типов",
        "9": "10 типов",
        "14": "15 типов",
        "19": "20 типов"
      }
    },
    "crateAttachmentNumMax": {
      "key": "crateAttachmentNumMax",
      "category": "Crates",
      "categoryTitle": "Лут и содержимое ящиков",
      "title": "Максимальное количество аксессуаров для оружия в ящиках",
      "description": "Максимальное количество аттачментов в ящике.",
      "technicalTerm": "crateAttachmentNumMax ($STR_params_crateAttachmentNumMax)",
      "defaultValue": 15,
      "defaultLabel": "15 шт.",
      "values": [
        0,
        1,
        3,
        5,
        10,
        15,
        20,
        25,
        30
      ],
      "options": [
        {
          "value": 0,
          "label": "Отсутствует",
          "rawText": "$STR_params_civ_traffic_none"
        },
        {
          "value": 1,
          "label": "Да (включено)",
          "rawText": "1"
        },
        {
          "value": 3,
          "label": "3 шт.",
          "rawText": "3"
        },
        {
          "value": 5,
          "label": "5 шт.",
          "rawText": "5"
        },
        {
          "value": 10,
          "label": "10 шт.",
          "rawText": "10"
        },
        {
          "value": 15,
          "label": "15 шт.",
          "rawText": "15"
        },
        {
          "value": 20,
          "label": "20 шт.",
          "rawText": "20"
        },
        {
          "value": 25,
          "label": "25 шт.",
          "rawText": "25"
        },
        {
          "value": 30,
          "label": "30 шт.",
          "rawText": "30"
        }
      ],
      "optionsByValue": {
        "0": "Отсутствует",
        "1": "Да (включено)",
        "3": "3 шт.",
        "5": "5 шт.",
        "10": "10 шт.",
        "15": "15 шт.",
        "20": "20 шт.",
        "25": "25 шт.",
        "30": "30 шт."
      }
    },
    "crateBackpackTypeMax": {
      "key": "crateBackpackTypeMax",
      "category": "Crates",
      "categoryTitle": "Лут и содержимое ящиков",
      "title": "Максимальное количество типов рюкзаков в ящиках",
      "description": "Максимальное количество типов рюкзаков в ящике.",
      "technicalTerm": "crateBackpackTypeMax ($STR_params_crateBackpackTypeMax)",
      "defaultValue": 0,
      "defaultLabel": "1 тип",
      "values": [
        0,
        2,
        4,
        9
      ],
      "options": [
        {
          "value": 0,
          "label": "1 тип",
          "rawText": "1"
        },
        {
          "value": 2,
          "label": "3 типа",
          "rawText": "3"
        },
        {
          "value": 4,
          "label": "5 типов",
          "rawText": "5"
        },
        {
          "value": 9,
          "label": "10 типов",
          "rawText": "10"
        }
      ],
      "optionsByValue": {
        "0": "1 тип",
        "2": "3 типа",
        "4": "5 типов",
        "9": "10 типов"
      }
    },
    "crateBackpackNumMax": {
      "key": "crateBackpackNumMax",
      "category": "Crates",
      "categoryTitle": "Лут и содержимое ящиков",
      "title": "Максимальное количество рюкзаков в ящиках",
      "description": "Максимальное количество рюкзаков в ящике.",
      "technicalTerm": "crateBackpackNumMax ($STR_params_crateBackpackNumMax)",
      "defaultValue": 3,
      "defaultLabel": "3 шт.",
      "values": [
        0,
        1,
        3,
        5,
        10,
        15
      ],
      "options": [
        {
          "value": 0,
          "label": "Отсутствует",
          "rawText": "$STR_params_civ_traffic_none"
        },
        {
          "value": 1,
          "label": "Да (включено)",
          "rawText": "1"
        },
        {
          "value": 3,
          "label": "3 шт.",
          "rawText": "3"
        },
        {
          "value": 5,
          "label": "5 шт.",
          "rawText": "5"
        },
        {
          "value": 10,
          "label": "10 шт.",
          "rawText": "10"
        },
        {
          "value": 15,
          "label": "15 шт.",
          "rawText": "15"
        }
      ],
      "optionsByValue": {
        "0": "Отсутствует",
        "1": "Да (включено)",
        "3": "3 шт.",
        "5": "5 шт.",
        "10": "10 шт.",
        "15": "15 шт."
      }
    },
    "crateVestTypeMax": {
      "key": "crateVestTypeMax",
      "category": "Crates",
      "categoryTitle": "Лут и содержимое ящиков",
      "title": "Максимальное количество типов жилетов в ящиках",
      "description": "Максимальное количество типов жилетов в ящике.",
      "technicalTerm": "crateVestTypeMax ($STR_params_crateVestTypeMax)",
      "defaultValue": 0,
      "defaultLabel": "1 тип",
      "values": [
        0,
        2,
        4,
        9
      ],
      "options": [
        {
          "value": 0,
          "label": "1 тип",
          "rawText": "1"
        },
        {
          "value": 2,
          "label": "3 типа",
          "rawText": "3"
        },
        {
          "value": 4,
          "label": "5 типов",
          "rawText": "5"
        },
        {
          "value": 9,
          "label": "10 типов",
          "rawText": "10"
        }
      ],
      "optionsByValue": {
        "0": "1 тип",
        "2": "3 типа",
        "4": "5 типов",
        "9": "10 типов"
      }
    },
    "crateVestNumMax": {
      "key": "crateVestNumMax",
      "category": "Crates",
      "categoryTitle": "Лут и содержимое ящиков",
      "title": "Максимальное количество жилетов в ящиках",
      "description": "Максимальное количество жилетов в ящике.",
      "technicalTerm": "crateVestNumMax ($STR_params_crateVestNumMax)",
      "defaultValue": 3,
      "defaultLabel": "3 шт.",
      "values": [
        0,
        1,
        3,
        5,
        10,
        15
      ],
      "options": [
        {
          "value": 0,
          "label": "Отсутствует",
          "rawText": "$STR_params_civ_traffic_none"
        },
        {
          "value": 1,
          "label": "Да (включено)",
          "rawText": "1"
        },
        {
          "value": 3,
          "label": "3 шт.",
          "rawText": "3"
        },
        {
          "value": 5,
          "label": "5 шт.",
          "rawText": "5"
        },
        {
          "value": 10,
          "label": "10 шт.",
          "rawText": "10"
        },
        {
          "value": 15,
          "label": "15 шт.",
          "rawText": "15"
        }
      ],
      "optionsByValue": {
        "0": "Отсутствует",
        "1": "Да (включено)",
        "3": "3 шт.",
        "5": "5 шт.",
        "10": "10 шт.",
        "15": "15 шт."
      }
    },
    "crateHelmetTypeMax": {
      "key": "crateHelmetTypeMax",
      "category": "Crates",
      "categoryTitle": "Лут и содержимое ящиков",
      "title": "Максимальное количество типов шлемов в ящиках",
      "description": "Максимальное количество типов шлемов в ящике.",
      "technicalTerm": "crateHelmetTypeMax ($STR_params_crateHelmetTypeMax)",
      "defaultValue": 0,
      "defaultLabel": "1 тип",
      "values": [
        0,
        2,
        4,
        9
      ],
      "options": [
        {
          "value": 0,
          "label": "1 тип",
          "rawText": "1"
        },
        {
          "value": 2,
          "label": "3 типа",
          "rawText": "3"
        },
        {
          "value": 4,
          "label": "5 типов",
          "rawText": "5"
        },
        {
          "value": 9,
          "label": "10 типов",
          "rawText": "10"
        }
      ],
      "optionsByValue": {
        "0": "1 тип",
        "2": "3 типа",
        "4": "5 типов",
        "9": "10 типов"
      }
    },
    "crateHelmetNumMax": {
      "key": "crateHelmetNumMax",
      "category": "Crates",
      "categoryTitle": "Лут и содержимое ящиков",
      "title": "Максимальное количество шлемов в ящиках",
      "description": "Максимальное количество шлемов в ящике.",
      "technicalTerm": "crateHelmetNumMax ($STR_params_crateHelmetNumMax)",
      "defaultValue": 3,
      "defaultLabel": "3 шт.",
      "values": [
        0,
        1,
        3,
        5,
        10,
        15
      ],
      "options": [
        {
          "value": 0,
          "label": "Отсутствует",
          "rawText": "$STR_params_civ_traffic_none"
        },
        {
          "value": 1,
          "label": "Да (включено)",
          "rawText": "1"
        },
        {
          "value": 3,
          "label": "3 шт.",
          "rawText": "3"
        },
        {
          "value": 5,
          "label": "5 шт.",
          "rawText": "5"
        },
        {
          "value": 10,
          "label": "10 шт.",
          "rawText": "10"
        },
        {
          "value": 15,
          "label": "15 шт.",
          "rawText": "15"
        }
      ],
      "optionsByValue": {
        "0": "Отсутствует",
        "1": "Да (включено)",
        "3": "3 шт.",
        "5": "5 шт.",
        "10": "10 шт.",
        "15": "15 шт."
      }
    },
    "crateDeviceTypeMax": {
      "key": "crateDeviceTypeMax",
      "category": "Crates",
      "categoryTitle": "Лут и содержимое ящиков",
      "title": "Максимальное количество типов рюкзаков с устройствами в ящиках",
      "description": "Максимальное количество типов рюкзаков с устройствами в ящике.",
      "technicalTerm": "crateDeviceTypeMax ($STR_params_crateDeviceTypeMax)",
      "defaultValue": 2,
      "defaultLabel": "3 типа",
      "values": [
        0,
        2,
        4,
        9
      ],
      "options": [
        {
          "value": 0,
          "label": "1 тип",
          "rawText": "1"
        },
        {
          "value": 2,
          "label": "3 типа",
          "rawText": "3"
        },
        {
          "value": 4,
          "label": "5 типов",
          "rawText": "5"
        },
        {
          "value": 9,
          "label": "10 типов",
          "rawText": "10"
        }
      ],
      "optionsByValue": {
        "0": "1 тип",
        "2": "3 типа",
        "4": "5 типов",
        "9": "10 типов"
      }
    },
    "crateDeviceNumMax": {
      "key": "crateDeviceNumMax",
      "category": "Crates",
      "categoryTitle": "Лут и содержимое ящиков",
      "title": "Максимальное количество рюкзаков с устройствами в ящиках",
      "description": "Максимальное количество рюкзаков с устройствами в ящике.",
      "technicalTerm": "crateDeviceNumMax ($STR_params_crateDeviceNumMax)",
      "defaultValue": 3,
      "defaultLabel": "3 шт.",
      "values": [
        0,
        1,
        3,
        5,
        10,
        15
      ],
      "options": [
        {
          "value": 0,
          "label": "Отсутствует",
          "rawText": "$STR_params_civ_traffic_none"
        },
        {
          "value": 1,
          "label": "Да (включено)",
          "rawText": "1"
        },
        {
          "value": 3,
          "label": "3 шт.",
          "rawText": "3"
        },
        {
          "value": 5,
          "label": "5 шт.",
          "rawText": "5"
        },
        {
          "value": 10,
          "label": "10 шт.",
          "rawText": "10"
        },
        {
          "value": 15,
          "label": "15 шт.",
          "rawText": "15"
        }
      ],
      "optionsByValue": {
        "0": "Отсутствует",
        "1": "Да (включено)",
        "3": "3 шт.",
        "5": "5 шт.",
        "10": "10 шт.",
        "15": "15 шт."
      }
    },
    "enableVehicleAutoLock": {
      "key": "enableVehicleAutoLock",
      "category": "VehicleLoot",
      "categoryTitle": "Лут и взлом техники",
      "title": "Активировать замки на вражеских машинах",
      "description": "Должны ли незанятые вражеские машины автоматически блокироваться, требуя взлома замков инженером-повстанцем?",
      "technicalTerm": "enableVehicleAutoLock ($STR_params_enableVehicleAutoLock)",
      "defaultValue": 1,
      "defaultLabel": "Включено",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Отключено",
          "rawText": "$STR_params_afk_disabled"
        },
        {
          "value": 1,
          "label": "Включено",
          "rawText": "$STR_params_afk_enabled"
        }
      ],
      "optionsByValue": {
        "0": "Отключено",
        "1": "Включено"
      }
    },
    "vehicleLockpickTime": {
      "key": "vehicleLockpickTime",
      "category": "VehicleLoot",
      "categoryTitle": "Лут и взлом техники",
      "title": "Время взлома замка вражеской техники",
      "description": "Время (в секундах), необходимое для вскрытия запертой вражеской техники отмычкой.",
      "technicalTerm": "vehicleLockpickTime ($STR_params_vehicleLockpickTime)",
      "defaultValue": 60,
      "defaultLabel": "60 сек.",
      "values": [
        30,
        60,
        120
      ],
      "options": [
        {
          "value": 30,
          "label": "30 сек.",
          "rawText": "30s"
        },
        {
          "value": 60,
          "label": "60 сек.",
          "rawText": "60s"
        },
        {
          "value": 120,
          "label": "120 сек.",
          "rawText": "120s"
        }
      ],
      "optionsByValue": {
        "30": "30 сек.",
        "60": "60 сек.",
        "120": "120 сек."
      }
    },
    "helmetLossChance": {
      "key": "helmetLossChance",
      "category": "MiscLoot",
      "categoryTitle": "Прочий лут и снаряжение",
      "title": "Шанс потери шлема при попадании в голову",
      "description": "Вероятность того, что шлем будет потерян или уничтожен, когда боец получает повреждение головы.",
      "technicalTerm": "helmetLossChance ($STR_params_helmetLossChance)",
      "defaultValue": 33,
      "defaultLabel": "Иногда",
      "values": [
        0,
        33,
        66,
        100
      ],
      "options": [
        {
          "value": 0,
          "label": "Никогда",
          "rawText": "$STR_params_helmetLossChance_0"
        },
        {
          "value": 33,
          "label": "Иногда",
          "rawText": "$STR_params_helmetLossChance_1"
        },
        {
          "value": 66,
          "label": "Часто",
          "rawText": "$STR_params_helmetLossChance_2"
        },
        {
          "value": 100,
          "label": "Всегда",
          "rawText": "$STR_params_helmetLossChance_3"
        }
      ],
      "optionsByValue": {
        "0": "Никогда",
        "33": "Иногда",
        "66": "Часто",
        "100": "Всегда"
      }
    },
    "helmetLossSound": {
      "key": "helmetLossSound",
      "category": "MiscLoot",
      "categoryTitle": "Прочий лут и снаряжение",
      "title": "Звуковой сигнал при потере шлема",
      "description": "Включить звуковые эффекты при потере или уничтожении шлемов.",
      "technicalTerm": "helmetLossSound ($STR_params_helmetLossSound)",
      "defaultValue": 1,
      "defaultLabel": "Да",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "A3A_diameterExtendedCaptureArea": {
      "key": "A3A_diameterExtendedCaptureArea",
      "category": "Experimental",
      "categoryTitle": "Экспериментальные параметры",
      "title": "Диаметр расширенной зоны захвата локаций",
      "description": "Расширяет стандартный радиус флага для захвата городов, баз и ресурсов (0 — стандарт Antistasi).",
      "technicalTerm": "A3A_diameterExtendedCaptureArea (метры)",
      "defaultValue": 0,
      "defaultLabel": "Традиционный",
      "values": [
        0,
        150,
        250,
        300,
        350,
        400,
        450,
        500
      ],
      "options": [
        {
          "value": 0,
          "label": "Традиционный",
          "rawText": "$STR_A3A_Params_diameterExtendedCaptureArea_traditional"
        },
        {
          "value": 150,
          "label": "150 м",
          "rawText": "150m"
        },
        {
          "value": 250,
          "label": "250 м",
          "rawText": "250m"
        },
        {
          "value": 300,
          "label": "300 м",
          "rawText": "300m"
        },
        {
          "value": 350,
          "label": "350 м",
          "rawText": "350m"
        },
        {
          "value": 400,
          "label": "400 м",
          "rawText": "400m"
        },
        {
          "value": 450,
          "label": "450 м",
          "rawText": "450m"
        },
        {
          "value": 500,
          "label": "500 м",
          "rawText": "500m"
        }
      ],
      "optionsByValue": {
        "0": "Традиционный",
        "150": "150 м",
        "250": "250 м",
        "300": "300 м",
        "350": "350 м",
        "400": "400 м",
        "450": "450 м",
        "500": "500 м"
      }
    },
    "A3U_disablePATCOMMortars": {
      "key": "A3U_disablePATCOMMortars",
      "category": "Experimental",
      "categoryTitle": "Экспериментальные параметры",
      "title": "Отключить PATCOM/виртуальную артиллерию",
      "description": "Отключает виртуальную артиллерию и артиллерию PATCOM.\\nВиртуальная артиллерия - это артиллерия, которая технически существует в мире, но не может быть эффективно подавлена.\\nАртиллерия PATCOM — это ИИ-управление физической артиллерией, приводящее к нечестной точности и скорости реакции.",
      "technicalTerm": "A3U_disablePATCOMMortars ($STR_params_disablePATCOMMortars)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "A3U_disableMortars": {
      "key": "A3U_disableMortars",
      "category": "Experimental",
      "categoryTitle": "Экспериментальные параметры",
      "title": "Отключить физическую артиллерию",
      "description": "Запрещает противникам использовать физическую артиллерию. Артиллерийские задания не отключаются.",
      "technicalTerm": "A3U_disableMortars ($STR_params_disableMortars)",
      "defaultValue": 0,
      "defaultLabel": "Нет",
      "values": [
        0,
        1
      ],
      "options": [
        {
          "value": 0,
          "label": "Нет",
          "rawText": "$STR_antistasi_dialogs_generic_button_no_text"
        },
        {
          "value": 1,
          "label": "Да",
          "rawText": "$STR_antistasi_dialogs_generic_button_yes_text"
        }
      ],
      "optionsByValue": {
        "0": "Нет",
        "1": "Да"
      }
    },
    "AIrevivesOutsideSquad": {
      "key": "AIrevivesOutsideSquad",
      "category": "Experimental",
      "categoryTitle": "Экспериментальные параметры",
      "title": "Расстояние, на котором ИИ может возрождать бойцов без сознания за пределами своего отряда.",
      "description": "Если параметр включен, и выведенный из строя ИИ-юнит не может быть поднят ни одним бойцом своего отряда, другие дружественные юниты в радиусе указанного количества метров попытаются поднять его. ИИ не будет поднимать юнитов другой стороны.",
      "technicalTerm": "AIrevivesOutsideSquad ($STR_params_AIrevivesOutsideSquad)",
      "defaultValue": -1,
      "defaultLabel": "Отключено",
      "values": [
        25,
        50,
        75,
        100,
        -1
      ],
      "options": [
        {
          "value": 25,
          "label": "25 м",
          "rawText": "25"
        },
        {
          "value": 50,
          "label": "50 м",
          "rawText": "50"
        },
        {
          "value": 75,
          "label": "75 м",
          "rawText": "75"
        },
        {
          "value": 100,
          "label": "100 м",
          "rawText": "100"
        },
        {
          "value": -1,
          "label": "Отключено",
          "rawText": "$STR_params_afk_disabled"
        }
      ],
      "optionsByValue": {
        "25": "25 м",
        "50": "50 м",
        "75": "75 м",
        "100": "100 м",
        "-1": "Отключено"
      }
    },
    "LogLevel": {
      "key": "LogLevel",
      "category": "Development",
      "categoryTitle": "Отладка и логирование",
      "title": "Уровень детализации логов сервера (.rpt)",
      "description": "Степень подробности диагностических записей в логе Arma 3.",
      "technicalTerm": "LogLevel ($STR_params_log_level)",
      "defaultValue": 2,
      "defaultLabel": "Информационные (Info)",
      "values": [
        1,
        2,
        3,
        4
      ],
      "options": [
        {
          "value": 1,
          "label": "Только ошибки (Error)",
          "rawText": "Error"
        },
        {
          "value": 2,
          "label": "Информационные (Info)",
          "rawText": "Info"
        },
        {
          "value": 3,
          "label": "Отладка (Debug)",
          "rawText": "Debug"
        },
        {
          "value": 4,
          "label": "Подробный лог (Verbose)",
          "rawText": "Verbose"
        }
      ],
      "optionsByValue": {
        "1": "Только ошибки (Error)",
        "2": "Информационные (Info)",
        "3": "Отладка (Debug)",
        "4": "Подробный лог (Verbose)"
      }
    },
    "A3A_logDebugConsole": {
      "key": "A3A_logDebugConsole",
      "category": "Development",
      "categoryTitle": "Отладка и логирование",
      "title": "Логировать использование отладочной консоли",
      "description": "Создаёт запись в логе сервера, когда определённые типы игроков используют отладочную консоль. Режимы: игнорировать всех, логировать только тех, кто не является разработчиком или логировать всех.",
      "technicalTerm": "A3A_logDebugConsole ($STR_params_A3A_logDebugConsole)",
      "defaultValue": 1,
      "defaultLabel": "Логировать не-разработчиков",
      "values": [
        -1,
        1,
        2
      ],
      "options": [
        {
          "value": -1,
          "label": "Игнорировать всех",
          "rawText": "$STR_params_A3A_logDebugConsole_none"
        },
        {
          "value": 1,
          "label": "Логировать не-разработчиков",
          "rawText": "$STR_params_A3A_logDebugConsole_allnondev"
        },
        {
          "value": 2,
          "label": "Логировать всех",
          "rawText": "$STR_params_A3A_logDebugConsole_all"
        }
      ],
      "optionsByValue": {
        "1": "Логировать не-разработчиков",
        "2": "Логировать всех",
        "-1": "Игнорировать всех"
      }
    }
  }
};

const SIDE_NAMES_RU = {
  Occ: 'Оккупанты (Occ)',
  Inv: 'Захватчики (Inv)',
  Reb: 'Повстанцы — игроки (Reb)',
  Riv: 'Соперники (Riv)',
  Civ: 'Гражданские (Civ)'
};

// Russian captions for machine status codes. The code itself stays in the
// data; the UI shows "подпись (код)" so the value can still be matched.
const STATUS_NAMES_RU = {
  draft: 'черновик',
  'draft-only': 'только черновик',
  validated: 'JSON проверен',
  'validated-unapplied': 'проверен, в игре не применён',
  'source-eligible': 'подходит по исходникам A3U',
  'not-delivered': 'в игру не передан',
  'pending-ack': 'передан в игру, ждём ответа',
  applied: 'принят в окне настройки A3U',
  'apply-rejected': 'отклонён игрой',
  'expired-no-ack': 'срок истёк, игра не ответила',
  'unknown-package': 'игра не знает этот пакет',
  'receipt-invalid': 'ответ игры не совпал',
  unknown: 'неизвестно',
  unverified: 'не проверено',
  incomplete: 'данные неполные',
  'metadata-complete': 'метаданные заполнены',
  match: 'совпадает',
  mismatch: 'не совпадает',
  pass: 'пройдена',
  blocked: 'заблокировано'
};

function formatStatus(code) {
  if (code === undefined || code === null || code === '') return '—';
  const label = STATUS_NAMES_RU[code];
  return label ? `${label} (${code})` : String(code);
}

function getParam(key) {
  return ANTISTASI_PRESENTATION_CATALOG.params[key] || null;
}

function getCategory(categoryKey) {
  return ANTISTASI_PRESENTATION_CATALOG.categories[categoryKey] || null;
}

function formatParamTitle(key) {
  const p = getParam(key);
  return p ? p.title : key;
}

function formatParamDescription(key) {
  const p = getParam(key);
  return p ? p.description : '';
}

function formatParamTechnical(key) {
  const p = getParam(key);
  return p ? p.technicalTerm : key;
}

function formatParamValue(key, value) {
  if (value === undefined || value === null) return '— не задано —';
  const p = getParam(key);
  if (!p) return String(value);
  const label = p.optionsByValue[String(value)];
  return label !== undefined ? label : String(value);
}

function formatCategoryTitle(categoryKey) {
  const c = getCategory(categoryKey);
  return c ? c.title : categoryKey;
}

function formatCategoryDescription(categoryKey) {
  const c = getCategory(categoryKey);
  return c ? c.description : '';
}

function formatFactionName(side, key, catalog) {
  if (!key) return '— не задано —';
  if (catalog?.factionTemplates?.[side]) {
    const item = catalog.factionTemplates[side].find(t => t.key === key);
    if (item) return `${item.displayName} (${key})`;
  }
  return key;
}

function formatDraftPreview(draft, catalog) {
  if (!draft) return 'Черновик не создан.';
  const lines = [];
  lines.push('=== ЧЕРНОВИК НАСТРОЕК КАМПАНИИ (по исходникам A3U, в игру не передан) ===');
  lines.push(`ID: ${draft.id || 'новый'} · Ревизия: ${draft.revision ?? 0} · Статус: ${formatStatus(draft.status || 'draft')}`);
  lines.push(`Создан: ${draft.createdAt || '—'} · Изменён: ${draft.updatedAt || '—'}`);
  lines.push('Доступность в игре: неизвестна (её проверяет только сервер через A3A_setup_loadedPatches)');
  lines.push('');
  lines.push('--- ФРАКЦИИ ПО СТОРОНАМ ---');
  for (const side of ['Occ', 'Inv', 'Reb', 'Riv', 'Civ']) {
    const key = draft.factionTemplates?.[side];
    const sideLabel = SIDE_NAMES_RU[side] || side;
    const name = formatFactionName(side, key, catalog);
    lines.push(`  • ${sideLabel}: ${name}`);
  }
  lines.push('');

  const params = draft.a3uParams || {};
  const paramKeys = Object.keys(params);
  lines.push(`--- ПАРАМЕТРЫ КАМПАНИИ (явно задано: ${paramKeys.length} из 135) ---`);
  if (!paramKeys.length) {
    lines.push('  (Все 135 параметров используют штатные значения по умолчанию Antistasi Ultimate v12.0.3)');
  } else {
    // Group configured params by category
    const byCategory = {};
    for (const key of paramKeys) {
      const p = getParam(key);
      const catId = p ? p.category : 'Прочее';
      if (!byCategory[catId]) byCategory[catId] = [];
      byCategory[catId].push(key);
    }

    for (const [catId, keys] of Object.entries(byCategory)) {
      const catTitle = formatCategoryTitle(catId);
      lines.push(`[${catTitle}]`);
      for (const key of keys) {
        const p = getParam(key);
        const title = p ? p.title : key;
        const val = params[key];
        const valLabel = formatParamValue(key, val);
        lines.push(`  • ${title} (${key}): ${valLabel} [значение: ${val}]`);
      }
      lines.push('');
    }
  }

  return lines.join('\n');
}

function formatPackagePreview(pkg) {
  if (!pkg) return 'Пакет не создан.';
  const lines = [];
  lines.push('=== ПАКЕТ НАСТРОЕК КАМПАНИИ ANTISTASI ULTIMATE · ПРЕДПРОСМОТР ===');
  lines.push(`Формат: ${pkg.format || 'v1'} · Статус: ${formatStatus(pkg.status || 'validated-unapplied')}`);
  lines.push(`Карта: ${pkg.target?.worldId || '—'} (класс миссии: ${pkg.target?.missionClass || '—'})`);
  lines.push(`Версия мода: ${pkg.target?.mod || 'Antistasi Ultimate'} ${pkg.target?.version || '12.0.3'} (коммит: ${pkg.target?.sourceCommit ? pkg.target.sourceCommit.slice(0, 8) : '—'})`);
  lines.push(`SHA-256 пакета: ${pkg.packageSha256 || '—'}`);
  lines.push('');

  const fields = pkg.a3aSaveDataFields;
  if (fields) {
    lines.push('--- ВЫБРАННЫЕ ФРАКЦИИ (в порядке A3U: оккупанты, захватчики, повстанцы, гражданские, соперники) ---');
    const order = ['Occ', 'Inv', 'Reb', 'Civ', 'Riv'];
    const factions = fields.factions || [];
    order.forEach((side, idx) => {
      const sideLabel = SIDE_NAMES_RU[side] || side;
      const key = factions[idx] || '—';
      lines.push(`  • ${sideLabel}: ${key}`);
    });
    lines.push('');

    const rawParams = fields.params || [];
    lines.push(`--- ПАРАМЕТРЫ КАМПАНИИ В ПАКЕТЕ (${rawParams.length} шт.) ---`);

    // Group by category
    const byCategory = {};
    for (const [key, val] of rawParams) {
      const p = getParam(key);
      const catId = p ? p.category : 'Прочее';
      if (!byCategory[catId]) byCategory[catId] = [];
      byCategory[catId].push([key, val]);
    }

    for (const [catId, items] of Object.entries(byCategory)) {
      const catTitle = formatCategoryTitle(catId);
      lines.push(`[${catTitle}]`);
      for (const [key, val] of items) {
        const p = getParam(key);
        const title = p ? p.title : key;
        const valLabel = formatParamValue(key, val);
        lines.push(`  • ${title} (${key}): ${valLabel} [значение в пакете: ${val}]`);
      }
      lines.push('');
    }
  }

  if (pkg.transfer) {
    lines.push('--- ПЕРЕДАЧА В ЗАПУЩЕННУЮ ЛОКАЛЬНУЮ СЕССИЮ ARMA ---');
    lines.push(`Сессия: ${pkg.transfer.sessionId || '—'}`);
    lines.push(`Входящая папка сессии (inbox): ${pkg.transfer.setupDbName || '—'}`);
    lines.push(`Истекает (UTC): ${pkg.transfer.expiresAtUtc || '—'}`);
    lines.push('Пакет только доставлен: применить его нужно вручную в окне настройки A3U.');
    lines.push('');
  }

  if (pkg.receipt) {
    lines.push('--- ОТВЕТ ИГРЫ (ACK) ---');
    lines.push(`Статус: ${formatStatus(pkg.receipt.status)}`);
    lines.push(`Код причины: ${pkg.receipt.reasonCode || '—'}`);
    lines.push(`Время ответа: ${pkg.receipt.updatedAtUtc || '—'}`);
  }

  return lines.join('\n');
}

function formatPresetPreview(preset) {
  if (!preset) return 'Пресет ещё не создан.';
  const lines = [];
  lines.push('=== ОБЩИЙ ПРЕСЕТ МИССИИ ANTISTASI (черновик по исходникам A3U) ===');
  lines.push(`ID: ${preset.id || '—'} · Ревизия: ${preset.revision ?? 0} · Статус: ${formatStatus(preset.status || 'draft')}`);
  lines.push(`Карта: ${preset.target?.worldId || '—'} (класс миссии: ${preset.target?.missionClass || '—'})`);
  lines.push(`Создан: ${preset.createdAt || '—'} · Обновлён: ${preset.updatedAt || '—'}`);
  lines.push(`Передача в игру: ${formatStatus(preset.delivery?.status || 'not-delivered')} · Отпечаток источников: ${preset.sourceFingerprint ? preset.sourceFingerprint.slice(0, 16) + '…' : '—'}`);
  lines.push('');

  const factions = preset.selections?.factionTemplates;
  if (factions) {
    lines.push('--- ФРАКЦИИ ---');
    for (const [side, key] of Object.entries(factions)) {
      const sideLabel = SIDE_NAMES_RU[side] || side;
      lines.push(`  • ${sideLabel}: ${key || '— не задано —'}`);
    }
    lines.push('');
  }

  const params = preset.selections?.a3uParams || {};
  const paramEntries = Object.entries(params);
  lines.push(`--- ПАРАМЕТРЫ ПРЕСЕТА (${paramEntries.length} параметров) ---`);

  const byCategory = {};
  for (const [key, val] of paramEntries) {
    const p = getParam(key);
    const catId = p ? p.category : 'Прочее';
    if (!byCategory[catId]) byCategory[catId] = [];
    byCategory[catId].push([key, val]);
  }

  for (const [catId, items] of Object.entries(byCategory)) {
    const catTitle = formatCategoryTitle(catId);
    lines.push(`[${catTitle}]`);
    for (const [key, val] of items) {
      const p = getParam(key);
      const title = p ? p.title : key;
      const valLabel = formatParamValue(key, val);
      lines.push(`  • ${title} (${key}): ${valLabel} [значение: ${val}]`);
    }
    lines.push('');
  }

  return lines.join('\n');
}

const presentationExport = {
  catalog: ANTISTASI_PRESENTATION_CATALOG,
  categories: ANTISTASI_PRESENTATION_CATALOG.categories,
  params: ANTISTASI_PRESENTATION_CATALOG.params,
  sideNamesRu: SIDE_NAMES_RU,
  statusNamesRu: STATUS_NAMES_RU,
  formatStatus,
  getParam,
  getCategory,
  formatParamTitle,
  formatParamDescription,
  formatParamTechnical,
  formatParamValue,
  formatCategoryTitle,
  formatCategoryDescription,
  formatFactionName,
  formatDraftPreview,
  formatPackagePreview,
  formatPresetPreview
};

if (typeof window !== 'undefined') {
  window.ANTISTASI_PRESENTATION = presentationExport;
}

if (typeof module !== 'undefined' && module.exports) {
  module.exports = presentationExport;
}
