/*
    Situation on 8 November 2038, 06:00 («Australia 2038: Hold the West»).
    The offensive of 4 November took the north and the south. OSPD holds the northern, southern and eastern
    coasts and its columns are in central Australia, where no side has yet secured control. ORA keeps a few
    inland sectors and storms Willare, the last garrison in the north. NATO holds Perth and the two approaches
    (Leonora and the Nullarbor) with depleted ADF units and what is left of the exercise participants, about 65%.
    Read by A38_fnc_campaignBuild; see that function for the row layouts.
    Sides: 0 NATO (BLUFOR), 1 OSPD (OPFOR), 2 ORA (INDEPENDENT, allied with OSPD).
    F_STR counts men. The Ukrainian instructors wait in Perth under the UA_HOLD command until stage 3.
*/
[
    [2038, 11, 8, 6, 0],

    // sectorId, owner, control, state, fortification, government support, infrastructure, supply
    [
        ["W_PERTH",       0, 100, "STABLE",        45, 75, 100,  90],
        ["W_LEONORA",     0,  55, "THREATENED",    15, 65,  85,  50],
        ["W_NULLARBOR",   0,  40, "THREATENED",    10, 60,  85,  45],
        ["NW_WILLARE",    0,  45, "FIGHTING",      15, 35,  70,  55],
        ["N_DARWIN",      1,  80, "STABLE",        30, 30,  70,  75],
        ["C_ALICE",      -1,  80, "CONTESTED",     20, 40,  80,  60],
        ["C_PINEGAP",    -1,  70, "CONTESTED",     25, 45,  90,  55],
        ["C_COOBER",     -1,  85, "CONTESTED",     10, 45,  85,  55],
        ["S_PORTLINCOLN", 1,  65, "RESTORING",     15, 40,  85,  60],
        ["S_ADELAIDE",    1,  70, "RESTORING",     30, 40,  60,  70],
        ["S_TAILEM",      1,  80, "STABLE",        15, 30,  50,  65],
        ["SE_MILDURA",    1,  80, "STABLE",        10, 30,  65,  65],
        ["SE_MELBOURNE",  1,  85, "STABLE",        35, 30,  60,  80],
        ["E_BROKENHILL",  2,  70, "RESTORING",     15, 40,  80,  60],
        ["E_BATHURST",    2,  85, "STABLE",        20, 35,  90,  70],
        ["E_SYDNEY",      1,  95, "STABLE",        35, 30,  85,  85],
        ["NE_TOOWOOMBA",  2,  80, "STABLE",        15, 40,  90,  65],
        ["NE_BRISBANE",   1,  90, "STABLE",        30, 35,  90,  80],
        ["NE_MOUNTISA",   1,  75, "STABLE",        15, 35,  75,  60],
        ["NE_CAIRNS",     1,  75, "STABLE",        10, 45,  90,  60],
        ["T_HOBART",      1,  70, "RESTORING",     20, 45,  95,  65]
    ],

    // faction, side, type, strength, max strength, readiness, morale, sector, command, optional initial attack destination
    [
        // Australian Defence Force after the November defeat: units at a third to a half of their strength
        ["AUS",  0, "GAR",  22, 40, 50, 40, "W_PERTH",       "WCOM"],
        ["AUS",  0, "MOT",  10, 24, 40, 35, "W_PERTH",       "WCOM"],
        ["AUS",  0, "INF",  12, 24, 45, 40, "W_LEONORA",     "WCOM"],
        ["AUS",  0, "MOT",   8, 20, 40, 35, "W_NULLARBOR",   "WCOM"],
        ["AUS",  0, "GAR",  12, 20, 40, 35, "NW_WILLARE",    "WCOM"],
        // participants of the exercise after the retreat west, about 65% of their strength
        ["US",   0, "INF",  13, 20, 60, 55, "W_PERTH",       "WCOM"],
        ["USMC", 0, "INF",  10, 16, 60, 55, "W_LEONORA",     "WCOM"],
        ["UK",   0, "INF",  10, 16, 60, 55, "W_NULLARBOR",   "WCOM"],
        ["FR",   0, "INF",   8, 12, 60, 55, "W_PERTH",       "WCOM"],
        ["CA",   0, "INF",   6, 10, 60, 55, "W_LEONORA",     "WCOM"],
        // Ukrainian instructors, kept out of the line until stage 3
        ["UA",   0, "INF",  40, 60, 85, 60, "W_PERTH",       "UA_HOLD"],

        // the column that stormed Willare for four days: spent, under half strength, going on to Leonora alone
        ["PLA",  1, "MECH", 10, 24, 40, 40, "NW_WILLARE",    "ECOM", "W_LEONORA"],
        ["PLA",  1, "INF",  30, 30, 80, 80, "N_DARWIN",      "ECOM"],
        ["PLA",  1, "GAR",  30, 30, 75, 75, "N_DARWIN",      "ECOM"],
        ["RU",   1, "MOT",  24, 24, 70, 70, "N_DARWIN",      "ECOM"],
        ["TK",   1, "INF",  20, 20, 65, 65, "N_DARWIN",      "ECOM"],
        ["RU",   1, "MECH", 28, 28, 70, 70, "NE_MOUNTISA",   "ECOM"],
        ["PLA",  1, "MECH", 24, 24, 75, 75, "C_ALICE",       "ECOM"],
        ["ARD",  1, "INF",  20, 20, 65, 65, "C_ALICE",       "ECOM"],
        ["RU",   1, "MECH", 24, 28, 70, 70, "C_PINEGAP",     "ECOM"],
        ["TK",   1, "MOT",  20, 24, 65, 65, "C_COOBER",      "ECOM"],
        ["IR",   1, "INF",  16, 16, 70, 65, "C_COOBER",      "ECOM"],
        ["IR",   1, "INF",  16, 16, 70, 65, "S_PORTLINCOLN", "ECOM"],
        ["ARD",  1, "MOT",  24, 24, 75, 70, "S_PORTLINCOLN", "ECOM", "W_NULLARBOR"],
        ["PLA",  1, "GAR",  30, 30, 75, 70, "S_ADELAIDE",    "ECOM"],
        ["RU",   1, "INF",  24, 24, 70, 65, "S_ADELAIDE",    "ECOM"],
        ["RU",   1, "MECH", 28, 36, 65, 65, "S_TAILEM",      "ECOM"],
        ["PLA",  1, "ARM",  20, 24, 70, 70, "S_TAILEM",      "ECOM"],
        ["PLA",  1, "MOT",  20, 24, 70, 70, "SE_MILDURA",    "ECOM"],
        ["IR",   1, "INF",  12, 12, 70, 60, "SE_MILDURA",    "ECOM"],
        ["PLA",  1, "GAR",  36, 36, 80, 75, "SE_MELBOURNE",  "ECOM"],
        ["RU",   1, "INF",  20, 24, 70, 65, "SE_MELBOURNE",  "ECOM"],
        ["RU",   1, "GAR",  28, 28, 75, 70, "E_SYDNEY",      "ECOM"],
        ["PLA",  1, "GAR",  24, 24, 75, 70, "NE_BRISBANE",   "ECOM"],
        ["PLA",  1, "GAR",  16, 16, 70, 65, "NE_CAIRNS",     "ECOM"],
        ["RU",   1, "GAR",  20, 20, 70, 65, "T_HOBART",      "ECOM"],
        ["TK",   1, "INF",  14, 16, 65, 60, "T_HOBART",      "ECOM"],

        ["SEPMIL", 2, "INF",  16, 20, 60, 65, "NW_WILLARE",   "GCOM"],
        ["SEP",    2, "MOT",  14, 20, 65, 60, "NW_WILLARE",   "GCOM"],
        ["SEP",    2, "GAR",  40, 40, 80, 75, "E_BATHURST",   "GCOM"],
        ["SEP",    2, "MECH", 20, 24, 70, 70, "E_BATHURST",   "GCOM"],
        ["SEPMIL", 2, "INF",  16, 20, 60, 65, "E_BATHURST",   "GCOM"],
        ["SEP",    2, "MOT",  20, 24, 65, 60, "E_BROKENHILL", "GCOM"],
        ["SEPMIL", 2, "INF",  14, 16, 60, 60, "NE_TOOWOOMBA", "GCOM"],
        ["SEP",    2, "GAR",  24, 24, 75, 70, "NE_TOOWOOMBA", "GCOM"]
    ],

    // side, command, reserve (men), HQ sector, contingents [delay s, faction, type, strength, arrival sector, optional tag, optional staging sector].
    // Expeditionary forces are an off-map manpower pool, separate from each command's existing reserve.
    // Tagged rows have no date of their own: A38_fnc_sofActSchedule brings them forward as the Act goes on,
    // 1e9 means undated. Phase II begins with the first actual MAIN landing, which the loss of Perth delays.
    // HELD3 is never scheduled in this part of the story.
    [
        [0, "WCOM", 30, "W_PERTH", [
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
        ]],
        [1, "ECOM", 100, "SE_MELBOURNE", [
            [10800, "PLA", "MECH", 24, "N_DARWIN"],
            [18000, "RU",  "INF",  20, "SE_MELBOURNE"],
            [25200, "TK",  "MOT",  20, "N_DARWIN"],
            [32400, "ARD", "INF",  18, "S_ADELAIDE"]
        ]],
        [2, "GCOM", 50, "E_BATHURST", [
            [14400, "SEPMIL", "INF", 16, "E_BATHURST"],
            [28800, "SEP",    "MOT", 20, "NE_TOOWOOMBA"]
        ]]
    ],

    // government support, separatist support, west stability, east stability, escalation, civilian condition,
    // destruction, government legitimacy, separatist legitimacy, readiness to negotiate, west unity, east unity,
    // relations [W,E,G] x [W,E,G] (<0 hostile, >0 allied), war intensity (0 truce .. 4 critical)
    [40, 40, 45, 72, 65, 50, 30, 65, 30, 15, 60, 65, [[1, -1, -1], [-1, 1, 1], [-1, 1, 1]], 3],

    // optional opening campaign phase marker; legacy saves have no COALITION chain
    [["COALITION", 1, 0]]
]
