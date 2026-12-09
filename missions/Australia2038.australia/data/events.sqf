/*
    Political events and story chains. Read by A38_fnc_eventsEvaluate.

    [id, title, text, conditions, chance per simulated hour, cooldown s, exclusive group, effects]

    Conditions (all must hold):
      ["P", index, op, value]           political indicator (P_* index from a38_macros.hpp)
      ["LOSSES", side, op, value]       men lost by the side's command
      ["OWNS", side, sectorId]          ["NOTOWNS", side, sectorId]
      ["COUNT", side, op, value]        sectors held by the side
      ["CHAIN", chainId, op, stage]     story chain stage (0 when not started)
      ["TIME", op, seconds]             campaign time
      ["STATE", sectorId, state]        ["FIRED", eventId]   ["NOTFIRED", eventId]
      ["EVIDENCE", op, count]           genuine evidence found
      ["REL", a, b, op, value]          relation matrix entry
    op is one of ">=", "<=", "==", "!=".

    Effects: see A38_fnc_effectsApply.
    Indices used here: 0 gov support, 1 sep support, 2 west stability, 3 east stability, 4 escalation,
    5 civilians, 6 destruction, 7 gov legitimacy, 8 sep legitimacy, 9 negotiations, 10 west unity, 11 east unity.
*/
[
    // A. Crisis of American participation
    ["A_US_CRISIS", "Кризис американского участия",
     "После тяжёлых потерь Вашингтон сокращает участие в войне. Оставшиеся американские переброски отменены.",
     [["LOSSES", 0, ">=", 150], ["P", 2, "<=", 60]], 0.5, 1e9, "",
     [["CANCEL_ARRIVALS", 0, "US"], ["POLITICS", 10, -8], ["POLITICS", 2, -5]]],

    // B. Conflict inside the East coalition
    ["B_EAST_RIFT", "Разногласия в ОСПД",
     "Китайское командование хочет на время остановить фронт, остальные требуют наступать дальше. ОСПД берёт паузу.",
     [["P", 11, "<=", 55], ["LOSSES", 1, ">=", 120]], 0.4, 1e9, "",
     [["PAUSE", 1, 3600], ["POLITICS", 11, -6], ["HOLD_INTENSITY", 1, 7200]]],

    // C / chain 3. Separatist split
    ["C_SEP_SPLIT", "Раскол в ОРА",
     "Часть командиров ОРА перестала подчиняться центральному руководству.",
     [["P", 1, "<=", 40], ["LOSSES", 2, ">=", 60], ["CHAIN", "SEPSPLIT", "==", 0]], 0.5, 1e9, "",
     [["CHAIN", "SEPSPLIT", 1], ["POLITICS", 11, -5], ["POLITICS", 8, -5]]],
    ["C_SEP_TALKS", "ОРА ведёт отдельные переговоры",
     "Отколовшиеся командиры начали отдельные переговоры. Союз ОРА и ОСПД распался: стороны больше не поддерживают друг друга.",
     [["CHAIN", "SEPSPLIT", "==", 1]], 0.3, 1e9, "",
     [["CHAIN", "SEPSPLIT", 2], ["RELATION", 1, 2, 0], ["POLITICS", 9, 10]]],

    // D. Humanitarian catastrophe
    ["D_HUMANITARIAN", "Гуманитарная катастрофа",
     "Города остаются без воды и света, люди уходят тысячами. Всё громче требования начать переговоры.",
     [["P", 5, "<=", 35]], 0.6, 21600, "CRISIS",
     [["POLITICS", 9, 12], ["POLITICS", 7, -3], ["HOLD_INTENSITY", 1, 3600]]],

    // E. Failed negotiations
    ["E_TALKS_FAIL", "Переговоры сорваны",
     "Перемирие нарушено, стороны прервали переговоры.",
     [["P", 9, ">=", 50]], 0.25, 14400, "CRISIS",
     [["POLITICS", 9, -30], ["POLITICS", 4, 10], ["HOLD_INTENSITY", 3, 3600]]],

    // Ceasefire
    ["CEASEFIRE", "Прекращение огня",
     "Стороны объявили о прекращении огня. Крупные операции остановлены, но стычки ещё возможны.",
     [["P", 9, ">=", 75]], 0.5, 43200, "CRISIS",
     [["HOLD_INTENSITY", 0, 10800], ["POLITICS", 4, -10]]],

    // F. Partial withdrawal of a foreign contingent
    ["F_UK_WITHDRAWAL", "Частичный вывод британских войск",
     "Лондон объявил о сокращении контингента. Британские подразделения отходят к портам.",
     [["P", 10, "<=", 50]], 0.3, 1e9, "",
     [["WITHDRAW_FACTION", "UK"], ["CANCEL_ARRIVALS", 0, "UK"], ["POLITICS", 2, -5]]],
    ["F_IR_WITHDRAWAL", "Иран сокращает участие",
     "Иран отзывает свой контингент из Австралии.",
     [["P", 11, "<=", 45]], 0.3, 1e9, "",
     [["WITHDRAW_FACTION", "IR"], ["CANCEL_ARRIVALS", 1, "IR"], ["POLITICS", 3, -4]]],

    // G. New political movement
    ["G_NEW_MOVEMENT", "Новое политическое движение",
     "Часть населения выступила одновременно против ОРА и против присутствия иностранных войск.",
     [["P", 0, "<=", 42], ["P", 1, "<=", 42]], 0.3, 1e9, "",
     [["POLITICS", 9, 8], ["POLITICS", 8, -5], ["POLITICS", 7, -5]]],

    // Chain 1. Crisis of the southern front
    ["S1_SOUTH_PUSH", "ОСПД усиливает южную группировку",
     "ОСПД перебрасывает резервы через Мельбурн, чтобы усилить давление на юге.",
     [["TIME", ">=", 1800], ["OWNS", 1, "S_TAILEM"], ["CHAIN", "SOUTH", "==", 0]], 1, 1e9, "",
     [["CHAIN", "SOUTH", 1], ["RESERVE", 1, -20], ["ADD_ARRIVAL", 1, 1200, "RU", "MECH", 20, "SE_MELBOURNE"], ["HOLD_INTENSITY", 3, 7200]]],
    ["S1_SOUTH_BREAK", "Южный коридор блокирован",
     "Аделаида вне контроля НАТО. ОСПД использует южный коридор, чтобы давить на оставшиеся позиции.",
     [["CHAIN", "SOUTH", "==", 1], ["NOTOWNS", 0, "S_ADELAIDE"]], 1, 1e9, "SOUTHRES",
     [["CHAIN", "SOUTH", 2], ["POLITICS", 2, -10], ["POLITICS", 4, 5]]],
    ["S1_SOUTH_HELD", "Южный фронт устоял",
     "Наступление на Аделаиду остановлено. ОСПД понёс потери и закрепляется.",
     [["CHAIN", "SOUTH", "==", 1], ["TIME", ">=", 21600], ["OWNS", 0, "S_ADELAIDE"]], 1, 1e9, "SOUTHRES",
     [["CHAIN", "SOUTH", 2], ["POLITICS", 2, 5], ["POLITICS", 11, -5]]],

    // Chain 2. Arrival of reinforcements (first wave is the scheduled contingents)
    ["S2_SECOND_WAVE", "Ещё одна рота",
     "Вашингтон отправил в Перт ещё одну механизированную роту. Больше никто ничего не обещает.",
     [["TIME", ">=", 43200], ["OWNS", 0, "W_PERTH"], ["P", 10, ">=", 55], ["CHAIN", "COALITION", "!=", 1]], 0.5, 1e9, "",
     [["ADD_ARRIVAL", 0, 1800, "US", "MECH", 14, "W_PERTH"]]],
    ["S2_PERTH_LOST", "Переброска сорвана",
     "Перт потерян. Подкрепления НАТО не могут высадиться.",
     [["NOTOWNS", 0, "W_PERTH"], ["CHAIN", "COALITION", "==", 0]], 1, 1e9, "",
     [["CANCEL_ARRIVALS", 0, ""], ["POLITICS", 10, -15], ["POLITICS", 2, -15]]],
    ["S2_PERTH_BLOCKED", "Высадка в Перте отложена",
     "Перт потерян. Контингенты ждут вдали от берега. Верните город, и высадка возобновится.",
     [["NOTOWNS", 0, "W_PERTH"], ["CHAIN", "COALITION", ">=", 1]], 1, 1e9, "",
     [["POLITICS", 10, -8], ["POLITICS", 2, -10]]],

    // Chain 4. Investigation of the Port Lincoln shelling of 3 November
    ["S4_INQUIRY_OPEN", "Расследование обстрела Порт-Линкольна",
     "Военная прокуратура НАТО открыла дело об обстреле 3 ноября. На фронте появились свидетельства, но часть из них может оказаться подделкой.",
     [["TIME", ">=", 3600], ["CHAIN", "INQUIRY", "==", 0], ["CHAIN", "COALITION", "!=", 1]], 1, 1e9, "",
     [["CHAIN", "INQUIRY", 1], ["EVIDENCE_SPAWN", 3]]],
    ["S4_INQUIRY_TRUTH", "Ответственность за обстрел установлена",
     "Собранные доказательства указывают: обстрел организовали радикалы из руководства ОРА при содействии представителей ОСПД.",
     [["CHAIN", "INQUIRY", "==", 1], ["EVIDENCE", ">=", 2]], 1, 1e9, "",
     [["CHAIN", "INQUIRY", 2], ["POLITICS", 8, -15], ["POLITICS", 11, -10], ["POLITICS", 9, 10], ["POLITICS", 4, -5]]],

    // Chain 5. International crisis
    ["S5_INTL_CRISIS", "Международный кризис",
     "После крупного инцидента риск эскалации за пределы Австралии резко вырос. Начались экстренные консультации.",
     [["P", 4, ">=", 80], ["CHAIN", "INTL", "==", 0]], 1, 1e9, "",
     [["CHAIN", "INTL", 1], ["POLITICS", 9, 5]]],
    ["S5_INTL_EXPAND", "Расширение иностранного присутствия",
     "Консультации провалились. ОСПД объявил о дополнительной переброске войск, НАТО спорит, отвечать ли тем же.",
     [["CHAIN", "INTL", "==", 1], ["P", 9, "<=", 40]], 0.5, 1e9, "INTLRES",
     [["CHAIN", "INTL", 2], ["ADD_ARRIVAL", 1, 3600, "PLA", "MECH", 24, "N_DARWIN"], ["POLITICS", 4, 10]]],
    ["S5_INTL_DEESCALATE", "Деэскалация",
     "Великие державы договорились о сдерживании. Бои стихают.",
     [["CHAIN", "INTL", "==", 1], ["P", 9, ">=", 50]], 0.5, 1e9, "INTLRES",
     [["CHAIN", "INTL", 2], ["HOLD_INTENSITY", 1, 7200], ["POLITICS", 4, -15]]]
]
