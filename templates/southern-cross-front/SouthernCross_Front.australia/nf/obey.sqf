// «Южный крест · Фронт» — приказы в разговоре: кто и что выполнит по слову игрока (в том числе не из его группы).
// Решает сервер: доверие T (−1..1), страх F (0..1.5), служба (сторона, звание, репутация) и нрав человека (из id — всегда один и тот же).
// Нейросети отдаётся готовое решение (какие приказы человек выполнит, какие нет и почему), поэтому слова и дела совпадают.
//   [NPC, игрок, оружие поднято] call NF_fnc_obJudge → [приказ → "trust"|"fear"|"duty"|"squad", факты, T, F, класс]
//   [NPC, игрок, приказ, аргумент, почему, точка взгляда] call NF_fnc_obGive → принят ли приказ
//   NF_ob (public, на NPC) — текущий приказ ("" — нет); NF_obBias — поправка сложности (ставит служба разговоров).

NF_obKeys = ["come","go","stay","hide","lie","hands","follow","getin","getout","guard","quiet"];
NF_obNames = createHashMapFromArray [
    ["come","подойти"], ["go","идти в указанное место"], ["stay","ждать на месте"], ["hide","спрятаться"], ["lie","лечь"], ["hands","поднять руки"],
    ["follow","идти за ним"], ["getin","сесть в машину"], ["getout","выйти из машины"], ["guard","охранять место"], ["quiet","молчать о нём"]
];

// клиент: точка, куда смотрит игрок (для «иди туда», «встань там»); [] — смотрит в небо или слишком далеко
NF_fnc_obAim = {
    params [["_npc",objNull,[objNull]]];
    private _a = AGLToASL (positionCameraToWorld [0,0,0]);
    private _b = AGLToASL (positionCameraToWorld [0,0,500]);
    private _hit = lineIntersectsSurfaces [_a,_b,player,_npc,true,1,"GEOM","NONE"];
    if (_hit isEqualTo []) exitWith {[]};
    ASLToAGL ((_hit select 0) select 0)
};

// там, где NPC локален: исполнить команду движка
NF_fnc_obLocal = {
    params [["_u",objNull,[objNull]],["_op","",[""]],["_a",[],[[]]]];
    if (isNull _u || {!local _u} || {!alive _u}) exitWith {};
    if (isRemoteExecuted && {!(remoteExecutedOwner in [0,2])}) exitWith {};
    private _agent = isAgent (teamMember _u);
    private _ready = {
        if (isNil {_u getVariable "NF_obHad"}) then {_u setVariable ["NF_obHad",[_u checkAIFeature "PATH",isForcedWalk _u],true]};
        [_u, "enableAI", "MOVE"] call NF_fnc_netCall;
        [_u, "enableAI", "PATH"] call NF_fnc_netCall;
    };
    switch (_op) do {
        case "go": {
            _a params ["_to",["_fast",false]];
            call _ready;
            [_u, "setUnitPos", "AUTO"] call NF_fnc_netCall;
            _u doWatch objNull;
            if (_agent) then {_u setDestination [_to,"LEADER PLANNED",true]} else {_u doMove _to};
            if (_fast) then {[_u, "forceWalk", false] call NF_fnc_netCall};
            [_u, "forceSpeed", ([-1,_u getSpeed "FAST"] select _fast)] call NF_fnc_netCall;
        };
        case "stand": {
            _a params [["_pos","AUTO"]];
            call _ready;
            if (!_agent) then {doStop _u};
            [_u, "forceSpeed", -1] call NF_fnc_netCall;
            [_u, "setUnitPos", _pos] call NF_fnc_netCall;
        };
        case "watch": {_u doWatch (_a select 0)};
        case "hands": {
            call _ready;
            if (!_agent) then {doStop _u};
            [_u, "setUnitPos", "UP"] call NF_fnc_netCall;
            _u setVariable ["NF_obHands",true,true];
            if (!isNil "ace_captives_fnc_setSurrendered") then {[_u,true] call ace_captives_fnc_setSurrendered} else {
                [_u, "disableAI", "ANIM"] call NF_fnc_netCall;
                [_u,"AmovPercMstpSsurWnonDnon"] remoteExec ["switchMove",0];
            };
        };
        case "handsoff": {
            if (_u getVariable ["NF_obHands",false]) then {
                _u setVariable ["NF_obHands",false,true];
                if (!isNil "ace_captives_fnc_setSurrendered") then {
                    if !(_u getVariable ["ace_captives_isHandcuffed",false]) then {[_u,false] call ace_captives_fnc_setSurrendered};
                } else {
                    [_u, "enableAI", "ANIM"] call NF_fnc_netCall;
                    [_u,""] remoteExec ["switchMove",0];
                };
            };
        };
        case "in": {
            call _ready;
            [_u, "setUnitPos", "AUTO"] call NF_fnc_netCall;
            _u assignAsCargo (_a select 0);
            [_u] orderGetIn true;
        };
        case "force": {
            _a params [["_veh",objNull]];
            if (isNull objectParent _u && {alive _veh} && {_veh emptyPositions "cargo" > 0} && {locked _veh < 2}) then {_u moveInCargo _veh};
        };
        case "out": {
            unassignVehicle _u;
            [_u] orderGetIn false;
            if (!isNull objectParent _u) then {doGetOut _u};
        };
        case "free": {
            private _had = _u getVariable ["NF_obHad",[true,false]];
            _u setVariable ["NF_obHad",nil,true];
            [_u, "setUnitPos", "AUTO"] call NF_fnc_netCall;
            [_u, "forceSpeed", -1] call NF_fnc_netCall;
            [_u, "forceWalk", (_had select 1)] call NF_fnc_netCall;
            _u doWatch objNull;
            if !(_had select 0) exitWith {if (!_agent) then {doStop _u}; [_u, "disableAI", "PATH"] call NF_fnc_netCall};
            if (!_agent) then {
                private _g = group _u;
                _u doFollow leader _g;
                if (_u == leader _g && {count waypoints _g > 1}) then {_g setCurrentWaypoint [_g,currentWaypoint _g]};
            };
        };
    };
};

if (!isServer) exitWith {};

NF_ob_units = [];                    // кто сейчас выполняет приказ
if (isNil "NF_obBias") then {NF_obBias = 0};

// храбрость, упрямство, услужливость (0..1)
NF_fnc_obTraits = {
    private _id = _this getVariable ["NF_npcId",""];
    [21,22,23] apply {(([_id,_x] call NF_fnc_talkHash) mod 101) / 100}
};

// кто это для игрока
NF_fnc_obClass = {
    private _u = _this;
    if ([_u] call NF_fnc_isPlayerGroup) exitWith {"squad"};
    private _role = _u getVariable ["NF_npcRole",""];
    private _side = _u call NF_fnc_talkSide;
    if (_role == "special") exitWith {"special"};
    if (_side == "CIV") exitWith {"civ"};
    private _officer = rankId _u >= 3;
    if (_side != (NF_talk_cfg get "playerSide")) exitWith {["captive","eastoff"] select (_officer && {!captive _u})};
    if (_role == "pilot") exitWith {"pilot"};
    if (_officer || {_role == "ops"}) exitWith {"officer"};
    if (!isNil {(group _u) getVariable "A3W_gen"}) exitWith {"gen"};
    "soldier"
};

// [NPC, игрок, оружие поднято] → [доверие, страх, штраф репутации]
NF_fnc_obScores = {
    params ["_u","_pl","_armed"];
    private _town = _u getVariable ["NF_npcTown",""];
    private _here = NF_talk_kills getOrDefault [_town,0];
    private _all = NF_talk_killsAll;
    private _rep = ((missionNamespace getVariable ["NF_rep",0]) / 25) min 1;
    private _burn = [0,1] select ((missionNamespace getVariable ["NF_rep",0]) < 0);
    private _t = 0.5 * (_u getVariable ["NF_mood",0]) + 0.25 * _rep - 0.15 * (_here min 4) - 0.04 * (_all min 10)
        + 0.3 * (NF_civ_moodAdj getOrDefault [_town,0]);
    // страх: ствол, численность, слава группы, бой рядом
    private _f = 0;
    if (_armed) then {
        _f = _f + 0.35;
        private _wd = _pl weaponDirection (currentWeapon _pl);
        if (_wd vectorDotProduct ((eyePos _pl) vectorFromTo (eyePos _u)) > 0.95) then {_f = _f + 0.2};
    };
    private _men = {alive _x && {_x distance _u < 40}} count units group _pl;
    _f = _f + (0.05 * (_men - 1) max 0 min 0.2) + 0.05 * (_all min 5) + 0.1 * (_here min 4);
    if (sunOrMoon < 0.3) then {_f = _f + 0.05};
    if (allDeadMen findIf {_x distance2D _u < 150} >= 0) then {_f = _f + 0.1};
    // рядом свои с оружием — не так страшно
    private _side = _u call NF_fnc_talkSide;
    private _mates = (_u nearEntities ["CAManBase",60]) findIf {alive _x && {_x != _u} && {!captive _x} && {!([_x] call NF_fnc_isPlayerGroup)}
        && {if (_side == "CIV") then {side group _x == SX_sideE} else {(_x call NF_fnc_talkSide) == _side}}};
    if (_mates >= 0) then {_f = _f - 0.2};
    [_t max -1 min 1,_f max 0 min 1.5,_burn]
};

NF_fnc_obWord = {
    params ["_v","_steps","_words"];
    private _i = _steps findIf {_v < _x};
    if (_i < 0) then {_words select -1} else {_words select _i}
};

NF_fnc_obJudge = {
    params ["_u","_pl",["_armed",false]];
    private _cls = _u call NF_fnc_obClass;
    private _ok = createHashMap;
    private _facts = [];
    ([_u,_pl,_armed] call NF_fnc_obScores) params ["_t","_f","_burn"];
    (_u call NF_fnc_obTraits) params ["_brave","_stub","_help"];
    private _town = _u getVariable ["NF_npcTown",""];
    private _role = _u getVariable ["NF_npcRole",""];
    private _age = _u getVariable ["NF_npcAge",30];
    private _cuffed = _u getVariable ["ace_captives_isHandcuffed",false];
    private _repN = ((missionNamespace getVariable ["NF_rep",0]) / 25) min 1;
    private _why = "";
    private _who = "";

    // приказ → [порог доверия, порог страха]; порог 9 — недоступно
    private _table = [["stay",-0.15,0.3],["come",-0.05,0.4],["hide",-0.2,0.25],["lie",0.05,0.4],["hands",0.3,0.4],["follow",0.25,0.55],
        ["go",0.2,0.5],["getin",0.35,0.6],["getout",-0.4,0.3],["guard",9,9],["quiet",0.1,0.45]];
    private _will = -9;          // готовность по доброй воле или по службе
    private _fear = -9;          // готовность из страха
    private _mode = "trust";
    switch (_cls) do {
        case "squad": {
            _will = 5; _mode = "squad";
            _who = "Ты боец группы собеседника, приказы командира выполняешь.";
            _table = _table apply {if ((_x select 0) in ["hands","quiet"]) then {[_x select 0,9,9]} else {[_x select 0,0,9]}};
        };
        case "pilot": {
            _will = 1; _mode = "duty";
            _who = "Группа собеседника тебя спасает, его указания выполняешь.";
            _table = _table apply {if ((_x select 0) in ["hands","quiet","guard"]) then {[_x select 0,9,9]} else {[_x select 0,0,9]}};
        };
        case "soldier": {
            _will = 0.35 + 0.5 * _t + 0.3 * _repN - 0.25 * _burn - 0.15 * (_stub - 0.5); _mode = "duty";
            _who = "Ты боец союзного подразделения коалиции, не из группы собеседника: мелкую помощь на месте можешь оказать, но у тебя свой командир.";
            _why = "у тебя свой командир и задача подразделения";
            _table = [["stay",0.2,9],["come",0.15,9],["hide",0.3,9],["lie",0.2,9],["hands",9,9],["follow",0.45,9],["go",0.5,9],["getin",0.5,9],["getout",0.2,9],["guard",0.45,9],["quiet",9,9]];
        };
        case "gen": {
            _will = 0.35 + 0.5 * _t + 0.3 * _repN - 0.25 * _burn - 0.15 * (_stub - 0.5); _mode = "duty";
            _who = "Ты военный коалиции, твою группу ведёт свой командующий.";
            _why = "у группы приказ своего командования, бросить её нельзя";
            _table = [["stay",0.35,9],["come",0.3,9],["hide",0.45,9],["lie",0.35,9],["hands",9,9],["follow",9,9],["go",9,9],["getin",9,9],["getout",0.5,9],["guard",9,9],["quiet",9,9]];
        };
        case "officer": {
            _will = 0.7 * _t + 0.1 * _repN - 0.15 * _burn; _mode = "duty";
            _who = "Ты офицер коалиции из другого подразделения.";
            _why = "офицер не подчиняется командиру чужой группы";
            _table = [["stay",0.15,9],["come",0.3,9],["hide",0.35,9],["lie",0.5,9],["hands",9,9],["follow",9,9],["go",9,9],["getin",9,9],["getout",9,9],["guard",9,9],["quiet",9,9]];
        };
        case "eastoff": {
            private _guards = {alive _x && {_x distance _u < 80}} count (_u getVariable ["NF_detail",[]]);
            _will = 0.6 * _t;
            if (_guards == 0) then {_fear = _f * (1.15 - 0.7 * (_brave max 0.6)) - 0.15 * _stub};
            _who = ["Ты офицер противника под своей охраной: командовать собой не позволишь.","Ты офицер противника, охраны у тебя больше нет."] select (_guards == 0);
            _why = ["рядом твоя охрана","офицер противника чужим приказам не подчиняется"] select (_guards == 0);
            _table = _table apply {switch (_x select 0) do {case "stay": {["stay",0.1,0.35]}; case "come": {["come",0.25,0.4]}; case "quiet"; case "guard": {[_x select 0,9,9]}; default {[_x select 0,9,(_x select 2) + 0.1]}}};
        };
        case "captive": {
            _fear = (_f + 0.45) * (1.15 - 0.7 * _brave) - 0.15 * _stub - ([0,0.15] select (rankId _u >= 3));
            _will = 0.4 * _t;
            _who = "Ты в плену: слушаешься ровно настолько, насколько боишься или доверяешь.";
            _why = "враг тебе не командир, а бояться сильнее ты уже не станешь";
            _table = _table apply {if ((_x select 0) in ["guard","quiet"]) then {[_x select 0,9,9]} else {[_x select 0,(_x select 1) + 0.2,(_x select 2) - 0.1]}};
            if (_cuffed) then {_table = _table apply {if ((_x select 0) in ["stay","getout"]) then {_x} else {[_x select 0,9,9]}}; _why = "руки связаны, идти сам не можешь"};
        };
        case "special": {
            _who = "Ты никому здесь не подчиняешься: приказы собеседника не выполняешь.";
            _why = "ты сам отдаёшь приказы или связан своим делом";
            _table = _table apply {[_x select 0,9,9]};
        };
        default {
            _will = 0.7 * _t + 0.35 * (_help - 0.5);
            _fear = _f * (1.15 - 0.7 * _brave) - 0.15 * _stub;
            _who = "Ты гражданский: подчиняться не обязан, но можешь послушаться из доверия или из страха.";
            private _old = [0,0.15] select (_age > 64);
            private _deep = [0,0.15] select (_role in ["caster","reporter","doctor","police"]);
            private _night = [0,0.08] select (sunOrMoon < 0.3);
            private _pos = getPosATL _u;
            private _grey = !isNil "NF_fnc_isDead" && {_pos call NF_fnc_isDead};
            private _hot = [0,0.3] select (allDeadMen findIf {_x distance2D _u < 150} >= 0);
            private _occ = [0,0.1] select (!isNil "NF_fnc_ownerAt" && {(_pos call NF_fnc_ownerAt) == "EAST"});
            _table = _table apply {
                _x params ["_k","_d","_e"];
                if (_k in ["follow","go","getin"]) then {_d = _d + _old + _deep + _night + _occ - ([0,0.2] select _grey); _e = _e + _old + 0.5 * _deep};
                if (_k in ["hide","lie"]) then {_d = _d - _hot - ([0,0.1] select _grey)};
                [_k,_d,_e]
            };
            _why = switch (true) do {
                case (NF_talk_kills getOrDefault [_town,0] > 0): {"группа собеседника убивала здесь людей"};
                case (_t < -0.35): {"ты его ненавидишь и не веришь ему"};
                case (_stub > 0.75): {"командовать собой не даёшь никому"};
                case (_old > 0): {"возраст и здоровье не позволяют"};
                case (_occ > 0): {"за помощь коалиции на занятой территории наказывают, а у тебя дом и семья"};
                case (_deep > 0): {"у тебя своя служба и работа, бросить её не можешь"};
                default {"незнакомому вооружённому человеку ты ничего не должен"};
            };
        };
    };
    private _bias = missionNamespace getVariable ["NF_obBias",0];
    if !(_bias isEqualType 0) then {_bias = 0};
    private _inCar = !isNull objectParent _u;
    {
        _x params ["_k","_d","_e"];
        private _possible = switch (_k) do {
            case "getout": {_inCar};
            case "getin": {!_inCar && {!isNull ([_u,_pl] call NF_fnc_obCar)}};
            case "quiet"; case "stay": {true};
            default {!_inCar};
        };
        if (_possible) then {
            if (_d < 8 && {_will + _bias >= _d}) then {_ok set [_k,_mode]} else {
                if (_e < 8 && {_fear + _bias >= _e}) then {_ok set [_k,"fear"]};
            };
        };
    } forEach _table;

    // факты для нейросети
    private _yes = NF_obKeys select {_ok getOrDefault [_x,""] in ["trust","duty","squad"]};
    private _afraid = NF_obKeys select {(_ok getOrDefault [_x,""]) == "fear"};
    private _no = (NF_obKeys - ["getout","getin","quiet"]) select {!(_x in _ok)};
    private _say = {(_this apply {format ["%1 (%2)",NF_obNames get _x,_x]}) joinString ", "};
    _facts pushBack format ["Приказы собеседника. %1 Доверие к нему: %2. Страх перед ним: %3. Нрав: %4, %5, %6.",_who,
        [_t,[-0.5,-0.15,0.15,0.5],["враждебность","недоверие","настороженность","доверие","полное доверие"]] call NF_fnc_obWord,
        [_f,[0.12,0.35,0.6,0.9],["нет","лёгкий","заметный","сильный","панический"]] call NF_fnc_obWord,
        [_brave,[0.3,0.7],["пугливый","не из трусливых, но осторожный","смелый"]] call NF_fnc_obWord,
        [_stub,[0.3,0.7],["покладистый","в меру упрямый","упрямый"]] call NF_fnc_obWord,
        [_help,[0.3,0.7],["сам за себя","помогает, если не опасно","отзывчивый"]] call NF_fnc_obWord];
    if (_yes isNotEqualTo []) then {_facts pushBack format ["По его слову сделаешь: %1.",_yes call _say]};
    if (_afraid isNotEqualTo []) then {_facts pushBack format ["Только из страха, нехотя, сделаешь: %1.",_afraid call _say]};
    if (_no isNotEqualTo []) then {_facts pushBack format ["Откажешься: %1. Причина: %2.",(_no apply {NF_obNames get _x}) joinString ", ",_why]};
    private _now = _u getVariable ["NF_ob",""];
    if (_now in NF_obNames) then {_facts pushBack format ["Сейчас ты по его приказу уже выполняешь: %1.",NF_obNames get _now]};
    [_ok,_facts,_t,_f,_cls]
};

// машина, в которую можно посадить NPC: та, где сидит игрок, иначе ближайшая пустая или своя исправная
NF_fnc_obCar = {
    params ["_u","_pl"];
    private _isSquad = [_u] call NF_fnc_isPlayerGroup;
    private _rad = [60, 300] select _isSquad;
    private _seat = {alive _this && {_this emptyPositions "cargo" > 0} && {locked _this < 2} && {canMove _this}};
    private _v = objectParent _pl;
    if (!isNull _v && {_v distance _u < _rad} && {_v call _seat}) exitWith {_v};
    private _side = side group _pl;
    private _near = (_u nearEntities [["Car","Tank","Air","Ship"],_rad]) select {
        _x call _seat && {isNil {_x getVariable "A3W_gen"}} && {(crew _x findIf {
            alive _x && {!([_x] call NF_fnc_isPlayerGroup)} && {(_x getVariable ["NF_ob",""]) != "getin"}
            && {!_isSquad || {side group _x != _side && {!captive _x}}}
        }) < 0}
    };
    if (_near isEqualTo []) exitWith {objNull};
    private _rank = _near apply {[_x distance _u,_near find _x]};
    _rank sort true;
    _near select ((_rank select 0) select 1)
};

NF_fnc_obOp = {
    params ["_u","_op",["_a",[]]];
    [_u,_op,_a] remoteExecCall ["NF_fnc_obLocal",_u];
};

// точка назначения: [NPC, игрок, аргумент, точка взгляда] → позиция или []
NF_fnc_obWhere = {
    params ["_u","_pl","_arg","_aim"];
    private _to = [];
    private _parts = _arg splitString ":";
    switch (_parts param [0,""]) do {
        case "aim": {_to = _aim};
        case "house": {
            private _rooms = ([_u] call NF_fnc_obRooms);
            if (_rooms isNotEqualTo []) then {_to = selectRandom _rooms};
        };
        case "home": {_to = _u getVariable ["NF_home",_u getVariable ["NF_talkHome",[]]]};
        case "base": {_to = "WEST" call NF_fnc_basePos};
        case "town": {
            private _name = (_parts param [1,""]) call NF_fnc_talkLower;
            private _i = NF_towns findIf {((_x select 0) call NF_fnc_talkLower) == _name};
            if (_i >= 0) then {
                _to = ((NF_towns select _i) select 1) + [0];
            } else {
                if (!isNil "SX_poi") then {
                    private _j = SX_poi findIf {((_x select 1) call NF_fnc_talkLower) == _name};
                    if (_j >= 0) then {_to = ((SX_poi select _j) select 2) + [0]};
                };
            };
        };
        case "dir": {
            private _i = ["n","ne","e","se","s","sw","w","nw"] find (_parts param [1,""]);
            if (_i >= 0) then {_to = _u getPos [(parseNumber (_parts param [2,"80"])) max 10 min 800,_i * 45]};
        };
    };
    if (_to isEqualType [] && {count _to >= 2} && {_to findIf {!(_x isEqualType 0) || {!finite _x}} < 0}) then {
        if (count _to == 2) then {_to = _to + [0]};
        private _max = switch (_u call NF_fnc_obClass) do {case "captive": {500}; case "squad"; case "pilot": {45000}; case "soldier": {1200}; default {5000}};
        if (_u distance2D _to > _max || {surfaceIsWater _to}) then {[]} else {_to}
    } else {[]}
};
NF_fnc_obRooms = {
    params ["_u"];
    private _out = [];
    {
        private _r = _x buildingPos -1;
        if (_r isNotEqualTo []) exitWith {_out = _r};
    } forEach (nearestObjects [_u,["House"],70]);
    _out
};

// запомнить новую домашнюю точку персонажа после завершения перехода
NF_fnc_obPlace = {
    private _u = _this;
    if (isNull _u || {!isNull objectParent _u} || {surfaceIsWater getPosATL _u}) exitWith {};
    _u setVariable ["NF_talkHome", getPosATL _u];
};

// снять приказ
NF_fnc_obFree = {
    params ["_u"];
    if (isNull _u || {(_u getVariable ["NF_ob",""]) == ""}) exitWith {};
    private _was = _u getVariable ["NF_ob",""];
    _u setVariable ["NF_ob","",true];
    _u setVariable ["NF_obData",nil];
    _u setVariable ["NF_talkFollowUntil",0];
    NF_ob_units = NF_ob_units - [_u];
    if (!alive _u) exitWith {};
    if (_was == "hands") then {[_u,"handsoff"] call NF_fnc_obOp};
    _u call NF_fnc_obPlace;
    [_u,"free"] call NF_fnc_obOp;
    if !(_u getVariable ["NF_talkHeld",false]) then {_u setVariable ["NF_talkBusy",false,true]};
};

// страх отпустил: сбежать, обидеться, возможно донести
NF_fnc_obBreak = {
    params ["_u","_pl"];
    private _civ = (_u call NF_fnc_talkSide) == "CIV";
    (_u call NF_fnc_obTraits) params ["_brave","_stub"];
    private _from = [getPosATL _pl,getPosATL _u] select (isNull _pl);
    [_u] call NF_fnc_obFree;
    _u setVariable ["NF_mood",(((_u getVariable ["NF_mood",0]) - 0.2) max -1),true];
    private _away = _u getPos [120 + random 80,(_from getDir _u) - 25 + random 50];
    private _home = _u getVariable ["NF_home",_u getVariable ["NF_talkHome",_away]];
    private _to = if (_civ && {_u distance2D _home > 40} && {_u distance2D _home < 1500}) then {_home} else {_away};
    if (!surfaceIsWater _to) then {
        [_u,"go",[_to,true]] call NF_fnc_obOp;
        [_u] spawn {params ["_u"]; sleep 50; if (alive _u && {(_u getVariable ["NF_ob",""]) == ""}) then {[_u,"free"] call NF_fnc_obOp}};
    };
    if (_civ && {random 1 < 0.2 + 0.4 * _brave + 0.2 * _stub} && {(time - (_u getVariable ["NF_talkAlarmT",-1e6])) > (NF_talk_cfg get "alarmCool")}) then {
        [_u,_pl,"alarm",0,[],[]] call NF_fnc_talkAct;
    };
    ["OBEY",format ["%1 вышел из подчинения (страх отпустил)",_u getVariable ["NF_npcId",""]]] call NF_fnc_log;
};

NF_fnc_obGive = {
    params ["_u","_pl","_key",["_arg",""],["_mode","trust"],["_aim",[]]];
    if (isNull _u || {!alive _u} || {isNull _pl}) exitWith {false};
    private _str = if (_arg isEqualType "") then {_arg call NF_fnc_talkLower} else {""};
    private _num = if (_arg isEqualType 0 && {finite _arg}) then {_arg} else {0};
    private _cls = _u call NF_fnc_obClass;
    // «молчи о нас»: не двигает человека
    if (_key == "quiet") exitWith {
        _u setVariable ["NF_obQuiet",time + 1800];
        if (_mode == "fear") then {
            [_u,_pl] spawn {
                params ["_u","_pl"];
                (_u call NF_fnc_obTraits) params ["_brave","_stub"];
                private _until = time + 600;
                waitUntil {sleep 5; time > _until || {!alive _u} || {isNull _pl} || {_pl distance _u > 120}};
                if (alive _u && {random 1 < 0.15 + 0.5 * _brave}) then {
                    _u setVariable ["NF_obQuiet",0];
                    [_u,_pl,"alarm",0,[],[]] call NF_fnc_talkAct;
                };
            };
        };
        true
    };
    if (_key == "go" && {_str == "me"}) then {_key = "come"};
    if (_key == "go" && {_str == ""}) then {_str = "aim"};
    private _pos = [];
    private _veh = objNull;
    private _possible = switch (_key) do {
        case "go": {_pos = [_u,_pl,_str,_aim] call NF_fnc_obWhere; _pos isNotEqualTo []};
        case "hide": {
            private _rooms = [_u] call NF_fnc_obRooms;
            _pos = if (_rooms isEqualTo []) then {getPosATL _u} else {selectRandom _rooms};
            true
        };
        case "guard": {
            _pos = if (_aim isNotEqualTo [] && {_str == "aim"}) then {[_u,_pl,"aim",_aim] call NF_fnc_obWhere} else {[]};
            if (_pos isEqualTo []) then {_pos = getPosATL _u};
            true
        };
        case "getin": {_veh = [_u,_pl] call NF_fnc_obCar; !isNull _veh};
        case "getout": {!isNull objectParent _u};
        default {true};
    };
    if (!_possible) exitWith {
        ["OBEY",format ["приказ %1 невыполним у %2: нет точки, машины или слишком далеко",_key,_u getVariable ["NF_npcId",""]]] call NF_fnc_log;
        false
    };
    // боец группы: «за мной» — вернуться в строй
    if (_cls == "squad" && {_key == "follow"}) exitWith {
        if ((_u getVariable ["NF_ob",""]) == "") then {_u setVariable ["NF_ob","follow",true]};
        [_u] call NF_fnc_obFree;
        true
    };
    if ((_u getVariable ["NF_ob",""]) == "hands" && {_key != "hands"}) then {[_u,"handsoff"] call NF_fnc_obOp};
    private _life = switch (_key) do {
        case "stay": {300}; case "come": {150}; case "go": {400}; case "hide": {420}; case "lie": {150}; case "hands": {240};
        case "follow": {(if (_num > 0) then {_num} else {300}) max 60 min (NF_talk_cfg get "followMax")};
        case "guard": {900}; case "getin": {1500}; default {60};
    };
    if (_mode == "fear" && {_key in ["stay","hide"]}) then {_life = 150};
    if (_mode == "squad") then {_life = 1e6};
    private _was = _u getVariable ["NF_ob",""];
    private _data = createHashMapFromArray [["key",_key],["pl",_pl],["mode",_mode],["t",time],["until",time + _life],["pos",_pos],["veh",_veh],["state","move"],["cmd",0]];
    _u setVariable ["NF_obData",_data];
    _u setVariable ["NF_ob",_key,true];
    _u setVariable ["NF_talkLeaveTo",[]];
    _u setVariable ["NF_talkFollowUntil",[0,time + _life] select (_key == "follow")];
    _u setVariable ["NF_talkBusy",true,true];
    NF_ob_units pushBackUnique _u;
    // исполнять сразу, не дожидаясь закрытия окна
    if (_u getVariable ["NF_talkHeld",false]) then {
        _u setVariable ["NF_talkHeld",false];
        NF_talk_held = NF_talk_held - [_u];
        [_u,objNull,false] remoteExecCall ["NF_fnc_talkHoldLocal",_u];
    };
    if (_was in ["getin","follow"] && {!(_key in ["getin","follow"])} && {isNull objectParent _u}) then {[_u,"out"] call NF_fnc_obOp};
    switch (_key) do {
        case "stay": {[_u,"stand",["AUTO"]] call NF_fnc_obOp};
        case "lie": {[_u,"stand",["DOWN"]] call NF_fnc_obOp};
        case "hands": {[_u,"hands"] call NF_fnc_obOp};
        case "go"; case "hide"; case "guard": {
            if (_u distance2D _pos > 4) then {[_u,"go",[_pos,_key == "hide" || {_mode == "fear"}]] call NF_fnc_obOp};
        };
        case "getin": {[_u,"in",[_veh]] call NF_fnc_obOp};
        case "getout": {[_u,"out"] call NF_fnc_obOp};
    };
    // угрозу запоминают: и человек, и город
    if (_mode == "fear" && {time - (_u getVariable ["NF_obForcedT",-1e6]) > 120}) then {
        _u setVariable ["NF_obForcedT",time];
        _u setVariable ["NF_mood",((_u getVariable ["NF_mood",0]) - 0.1) max -1,true];
        if (_cls == "civ") then {
            private _town = _u getVariable ["NF_npcTown",""];
            NF_civ_moodAdj set [_town,((NF_civ_moodAdj getOrDefault [_town,0]) - 0.02) max -1];
        };
    };
    ["OBEY",format ["%1 (%2): %3 %4 — %5",_u getVariable ["NF_npcId",""],_cls,_key,_str,_mode]] call NF_fnc_log;
    true
};

// приказ всем рядом («всем лечь!»): каждый решает за себя
NF_fnc_obAll = {
    params ["_u","_pl","_key","_armed"];
    private _n = 0;
    {
        if (_n >= 8) exitWith {};
        if (_x != _u && {(_x call NF_fnc_talkSide) == "CIV"} && {[_x,_pl] call NF_fnc_talkEligible} && {!(_x getVariable ["NF_talkHeld",false])}) then {
            _n = _n + 1;
            [_x] call NF_fnc_talkIdentity;
            private _ok = ([_x,_pl,_armed] call NF_fnc_obJudge) select 0;
            if (_key in _ok) then {[_x,_pl,_key,"",_ok get _key] call NF_fnc_obGive};
        };
    } forEach (_pl nearEntities ["CAManBase",25]);
};

// [NPC, игрок, список действий, оружие поднято] → [список с приказами, приказ → почему, факты]
NF_fnc_obMerge = {
    params ["_u","_pl","_can","_armed"];
    ([_u,_pl,_armed] call NF_fnc_obJudge) params ["_ok","_facts"];
    _can = _can - ["follow","stop"];
    _can append (NF_obKeys select {_x in _ok});
    if ((_u getVariable ["NF_ob",""]) != "") then {_can pushBack "stop"};
    if (time < (_u getVariable ["NF_obQuiet",0])) then {_can = _can - ["alarm"]};
    [_can,_ok,_facts]
};

// запасной режим: слова игрока → [приказ, аргумент] или []
NF_fnc_obParse = {
    private _t = " " + (_this call NF_fnc_talkLower);
    private _has = {_this findIf {_t find _x >= 0} >= 0};
    private _all = ["",  "all"] select ([" все "," всем"," каждый"] call _has);
    switch (true) do {
        case ([" молчи"," никому"," не доноси"," не докладыв"," не говори о нас"," не выдавай"] call _has): {["quiet",""]};
        case ([" из машины"," вылез"," вылаз"," высажив"] call _has): {["getout",""]};
        case ([" в машину"," садись в"," садитесь в"," залез"," грузись"," в кузов"," на борт"] call _has): {["getin",""]};
        case ([" руки"," сдавай"," на колени"] call _has): {["hands",_all]};
        case ([" ложись"," ложитесь"," лежать"," лечь"," на землю"," пригнись"] call _has): {["lie",_all]};
        case ([" прячь"," спрячь"," укрой"," в укрытие"," в подвал"," в дом"," по домам"] call _has): {["hide",_all]};
        case ([" за мной"," следуй"," со мной"," проводи"] call _has): {["follow",300]};
        case ([" ко мне"," подойди"," сюда"] call _has): {["come",""]};
        case ([" свобод"," можешь идти"," вольно"," отбой"] call _has): {["stop",0]};
        case ([" туда"," встань там"," вон там"] call _has): {["go","aim"]};
        case ([" прикрой"," охраняй"," держи позици"," карауль"," стереги"] call _has): {["guard",""]};
        case ([" стой"," стоять"," замри"," жди"," оставайся"," ни с места"," не двига"] call _has): {["stay",_all]};
        default {[]};
    }
};

// исполнение и сроки
NF_fnc_obTick = {
    NF_ob_units = NF_ob_units select {!isNull _x};
    {
        private _u = _x;
        private _d = if (isNull _u) then {createHashMap} else {_u getVariable ["NF_obData",createHashMap]};
        if (isNull _u || {!alive _u} || {count _d == 0}) then {
            NF_ob_units = NF_ob_units - [_u];
            if (!isNull _u && {!alive _u}) then {_u setVariable ["NF_ob","",true]};
            continue;
        };
        if (_u getVariable ["NF_talkHeld",false]) then {continue};
        private _key = _d get "key";
        private _pl = _d get "pl";
        private _mode = _d get "mode";
        private _far = [1e6,_u distance _pl] select (!isNull _pl && {alive _pl});
        if (_mode == "fear") then {
            (_u call NF_fnc_obTraits) params ["_brave"];
            // присмотр: рядом двое бойцов группы — не сбежишь
            private _watch = if (isNull _pl) then {0} else {{alive _x && {_x distance _u < 15}} count units group _pl};
            private _away = _far > 45 || {_far > 10 && {_watch < 2} && {isNull objectParent _u} && {abs (((_pl getRelDir _u) + 180) mod 360 - 180) > 100} && {random 1 < 0.03 + 0.08 * _brave}};
            if (_away) then {[_u,_pl] call NF_fnc_obBreak; continue};
        };
        if (time > (_d get "until")) then {[_u] call NF_fnc_obFree; continue};
        switch (_key) do {
            case "follow": {
                if (_far > 500) exitWith {[_u] call NF_fnc_obFree};
                private _mine = objectParent _u;
                private _his = objectParent _pl;
                if (!isNull _mine) exitWith {
                    if (isNull _his && {speed _mine < 3}) then {[_u,"out"] call NF_fnc_obOp};
                };
                if (!isNull _his) exitWith {
                    if (_mode != "fear" && {_far < 40} && {abs speed _his < 8} && {_his emptyPositions "cargo" > 0}) then {
                        private _since = _d getOrDefault ["boardT",0];
                        if (_since == 0) then {_d set ["boardT",time]; [_u,"in",[_his]] call NF_fnc_obOp} else {
                            if (time - _since > 15 && {_far < 12}) then {[_u,"force",[_his]] call NF_fnc_obOp};
                        };
                    };
                };
                _d set ["boardT",0];
                if (_far > 7) then {[_u,"go",[getPosATL _pl,_far > 35 && {(_u getVariable ["NF_npcAge",30]) < 65}]] call NF_fnc_obOp};
            };
            case "come": {
                if ((_d get "state") == "there") exitWith {};
                if (_far < 4) exitWith {
                    _d set ["state","there"];
                    _d set ["until",((_d get "until") min (time + 90))];
                    [_u,"stand",["AUTO"]] call NF_fnc_obOp;
                    [_u,"watch",[_pl]] call NF_fnc_obOp;
                };
                if (_far > 300) exitWith {[_u] call NF_fnc_obFree};
                [_u,"go",[getPosATL _pl,_far > 35]] call NF_fnc_obOp;
            };
            case "go"; case "hide"; case "guard": {
                if ((_d get "state") == "there") exitWith {};
                private _pos = _d get "pos";
                private _stuck = speed _u < 0.5 && {time - (_d get "t") > 40};
                if (_u distance _pos < 3.5 || {_u distance2D _pos < 3 && {abs (((getPosATL _u) select 2) - (_pos select 2)) < 2}} || {_stuck && {_u distance2D _pos < 15}}) exitWith {
                    _d set ["state","there"];
                    if (_key == "go") then {_d set ["until",time + 180]};
                    [_u,"stand",[["AUTO","MIDDLE"] select (_key == "hide")]] call NF_fnc_obOp;
                    if (_key == "guard" && {!isNull _pl}) then {[_u,"watch",[_u getPos [80,_pl getDir _u]]] call NF_fnc_obOp};
                    _u call NF_fnc_obPlace;
                };
                if (speed _u < 0.5 && {time - (_d get "cmd") > 10}) then {
                    _d set ["cmd",time];
                    [_u,"go",[_pos,_key == "hide" || {_mode == "fear"}]] call NF_fnc_obOp;
                };
            };
            case "getin": {
                private _v = _d get "veh";
                if (isNull objectParent _u) exitWith {
                    if (!alive _v || {_v distance _u > 350} || {(_d get "state") == "there"}) exitWith {[_u] call NF_fnc_obFree};
                    if (time - (_d get "t") > 18 && {_v distance _u < 14}) then {[_u,"force",[_v]] call NF_fnc_obOp};
                    if (time - (_d get "t") > 90) then {[_u] call NF_fnc_obFree};
                };
                _d set ["state","there"];
                // машину бросили — сам выйдет
                private _with = (crew objectParent _u) findIf {[_x] call NF_fnc_isPlayerGroup};
                if (_with >= 0 || {_far < 30}) then {_d set ["cmd",time]} else {
                    if (time - (_d get "cmd") > 90 && {abs speed objectParent _u < 3}) then {[_u,"out"] call NF_fnc_obOp; _d set ["key","getout"]; _u setVariable ["NF_ob","getout",true]};
                };
            };
            case "getout": {if (isNull objectParent _u) then {[_u] call NF_fnc_obFree} else {[_u,"out"] call NF_fnc_obOp}};
        };
    } forEach (+NF_ob_units);
};

[] spawn {
    sleep 3;
    while {true} do {
        sleep 3;
        if (NF_ob_units isNotEqualTo []) then {call NF_fnc_obTick};
    };
};
["OBEY","приказы в разговорах готовы"] call NF_fnc_log;
