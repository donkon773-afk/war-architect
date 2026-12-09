/* War Architect — developer test of LLM-commanded bots on Takistan.
 * Three armies (USA / Russian Federation / Takistan Army as GUER), five squads each,
 * spawned on a triangle with ~5 km sides. Every squad is handed to Jev-Luna
 * Commander (Luna: strategy per side, Jev: squad tactics). The mission only builds
 * the stage, switches story beats (recon -> offensive), captures objectives,
 * performs the dismount of the IFV infantry (JLC has BOARD but no dismount) and
 * logs what every squad does to the RPT with the tag [WALLM] for later analysis. */

if (isNil "JLC_fnc_registerGroup") exitWith {
    diag_log text "[WALLM] Jev-Luna Commander is not loaded.";
    sleep 3;
    "WALLM_NoMod" call BIS_fnc_endMissionServer;
};

WALLM_act1 = 60 * (["WALLM_Act1", 8] call BIS_fnc_getParamValue);
WALLM_limit = 60 * (["WALLM_Limit", 60] call BIS_fnc_getParamValue);
WALLM_dismountScript = (["WALLM_Dismount", 1] call BIS_fnc_getParamValue) == 1;
WALLM_dismountDist = ["WALLM_DismountDist", 700] call BIS_fnc_getParamValue;
WALLM_act = 0;
publicVariable "WALLM_act";
WALLM_tactics = createHashMap;
WALLM_lastStrategy = createHashMap;
WALLM_groups = [];      // [group, sideKey, squadKey, role label]
WALLM_mech = [];        // [vehicle group, vehicle, dismount group, state "mounted" | "dismounted", sideKey, "mech" | "assault"]

WALLM_fnc_log = {
    params ["_format", ["_args", []]];
    diag_log text ("[WALLM] " + format ([_format] + _args));
};

/* three hostile sides */
resistance setFriend [west, 0]; west setFriend [resistance, 0];
resistance setFriend [east, 0]; east setFriend [resistance, 0];
west setFriend [east, 0]; east setFriend [west, 0];

/* ---------- 1. bases: triangle with ~5 km sides around the map centre ---------- */
private _center = [6400, 6000];
private _r = 5000 / sqrt 3;
WALLM_fnc_safe = {
    params ["_p"];
    private _safe = [_p, 0, 600, 12, 0, 0.18, 0, [], [_p, _p]] call BIS_fnc_findSafePos;
    if ((count _safe) < 2 || {(_safe distance2D _p) > 650}) then { _safe = _p };
    [_safe select 0, _safe select 1, 0]
};
private _bases = createHashMap;
{
    _x params ["_key", "_angle"];
    private _p = [(_center select 0) + _r * cos _angle, (_center select 1) + _r * sin _angle];
    _bases set [_key, [_p] call WALLM_fnc_safe];
} forEach [["WEST", 210], ["EAST", 330], ["GUER", 90]];
WALLM_bases = _bases;
publicVariable "WALLM_bases";
["bases WEST %1 EAST %2 GUER %3; distances W-E %4 m, W-G %5 m, E-G %6 m", [
    mapGridPosition (_bases get "WEST"), mapGridPosition (_bases get "EAST"), mapGridPosition (_bases get "GUER"),
    round ((_bases get "WEST") distance2D (_bases get "EAST")), round ((_bases get "WEST") distance2D (_bases get "GUER")), round ((_bases get "EAST") distance2D (_bases get "GUER"))]] call WALLM_fnc_log;

/* ---------- 2. objectives: bases (vital), centre (vital), three midpoints ---------- */
WALLM_objectives = [];      // [id, name, pos, isBase]
WALLM_fnc_placeName = {
    params ["_pos"];
    private _l = nearestLocations [_pos, ["NameCityCapital", "NameCity", "NameVillage", "NameLocal", "Hill"], 1500];
    if (_l isEqualTo [] || {text (_l select 0) isEqualTo ""}) then { mapGridPosition _pos } else { text (_l select 0) }
};
private _fnc_objective = {
    params ["_id", "_pos", "_owner", "_value", "_isBase", ["_title", ""]];
    private _name = if (_title isEqualTo "") then { [_pos] call WALLM_fnc_placeName } else { _title };
    [_id, _name, [_pos select 0, _pos select 1], _owner, _value] call JLC_fnc_addObjective;
    private _m = createMarker ["wallm_obj_" + _id, _pos];
    _m setMarkerShape "ELLIPSE";
    _m setMarkerSize [200, 200];
    _m setMarkerBrush "SolidBorder";
    _m setMarkerAlpha 0.4;
    private _l = createMarker ["wallm_lbl_" + _id, _pos];
    _l setMarkerType (["mil_objective", "mil_flag"] select _isBase);
    _l setMarkerText _name;
    WALLM_objectives pushBack [_id, _name, _pos, _isBase];
};
{
    _x params ["_key", "_side", "_label"];
    ["base_" + toLower _key, _bases get _key, _side, 3, true, _label + ": база"] call _fnc_objective;
} forEach [["WEST", west, "США"], ["EAST", east, "РФ"], ["GUER", resistance, "Армия Такистана"]];
["center", [[(_center select 0), (_center select 1), 0]] call WALLM_fnc_safe, "NONE", 3, false] call _fnc_objective;
{
    _x params ["_id", "_a", "_b"];
    private _pa = _bases get _a; private _pb = _bases get _b;
    [_id, [[((_pa select 0) + (_pb select 0)) / 2, ((_pa select 1) + (_pb select 1)) / 2, 0]] call WALLM_fnc_safe, "NONE", 2, false] call _fnc_objective;
} forEach [["mid_we", "WEST", "EAST"], ["mid_wg", "WEST", "GUER"], ["mid_eg", "EAST", "GUER"]];
publicVariable "WALLM_objectives";

WALLM_fnc_owner = {
    params ["_id"];
    private _row = JLC_storyObjectives get _id;
    if (isNil "_row") then { "NONE" } else { _row select 3 }
};
WALLM_fnc_paint = {
    params ["_id"];
    ("wallm_obj_" + _id) setMarkerColor (switch ([_id] call WALLM_fnc_owner) do {
        case "WEST": { "ColorWEST" };
        case "EAST": { "ColorEAST" };
        case "GUER": { "ColorGUER" };
        default { "ColorGrey" };
    });
};
{ [_x select 0] call WALLM_fnc_paint } forEach WALLM_objectives;

/* ---------- 3. forces: five squads per side ---------- */
private _armies = [
    ["WEST", west, "США", "rhsusf_m1a2sep1d_usarmy", "RHS_M2A3", "rhsusf_army_ocp_crewman",
        ["rhsusf_army_ocp_squadleader", "rhsusf_army_ocp_teamleader", "rhsusf_army_ocp_autorifleman", "rhsusf_army_ocp_rifleman", "rhsusf_army_ocp_riflemanat", "rhsusf_army_ocp_grenadier"],
        ["rhsusf_army_ocp_squadleader", "rhsusf_army_ocp_teamleader", "rhsusf_army_ocp_autorifleman", "rhsusf_army_ocp_machinegunner", "rhsusf_army_ocp_grenadier", "rhsusf_army_ocp_rifleman",
         "rhsusf_army_ocp_teamleader", "rhsusf_army_ocp_riflemanat", "rhsusf_army_ocp_javelin", "rhsusf_army_ocp_marksman", "rhsusf_army_ocp_medic", "rhsusf_army_ocp_rifleman"],
        ["rhsusf_army_ocp_sniper", "rhsusf_army_ocp_jfo", "rhsusf_army_ocp_fso", "rhsusf_army_ocp_rifleman"],
        "CUP_B_M1126_ICV_M2_Desert",
        ["rhsusf_army_ocp_squadleader", "rhsusf_army_ocp_machinegunner", "rhsusf_army_ocp_grenadier", "rhsusf_army_ocp_riflemanat", "rhsusf_army_ocp_autorifleman", "rhsusf_army_ocp_rifleman", "rhsusf_army_ocp_medic"],
        ["Сталь", "Молот", "Гроза", "Тень", "Клинок"], "b_"],
    ["EAST", east, "РФ", "rhs_t90a_tv", "rhs_bmp2_msv", "rhs_msv_armoredcrew",
        ["rhs_msv_junior_sergeant", "rhs_msv_machinegunner", "rhs_msv_LAT", "rhs_msv_grenadier", "rhs_msv_rifleman", "rhs_msv_rifleman"],
        ["rhs_msv_sergeant", "rhs_msv_junior_sergeant", "rhs_msv_machinegunner", "rhs_msv_machinegunner", "rhs_msv_grenadier", "rhs_msv_rifleman",
         "rhs_msv_junior_sergeant", "rhs_msv_LAT", "rhs_msv_RShG2", "rhs_msv_at", "rhs_msv_marksman", "rhs_msv_medic"],
        ["rhs_vdv_recon_sergeant", "rhs_vdv_recon_rifleman_scout", "rhs_vdv_recon_marksman", "rhs_vdv_recon_rifleman"],
        "rhs_btr80a_msv",
        ["rhs_msv_sergeant", "rhs_msv_machinegunner", "rhs_msv_grenadier", "rhs_msv_RShG2", "rhs_msv_LAT", "rhs_msv_rifleman", "rhs_msv_medic"],
        ["Гранит", "Таран", "Вихрь", "Сова", "Штурм"], "o_"],
    ["GUER", resistance, "Армия Такистана", "CUP_O_T72_TKA", "CUP_O_BMP2_TKA", "CUP_O_TK_Crew",
        ["CUP_O_TK_Soldier_SL", "CUP_O_TK_Soldier_AR", "CUP_O_TK_Soldier_LAT", "CUP_O_TK_Soldier_GL", "CUP_O_TK_Soldier", "CUP_O_TK_Soldier"],
        ["CUP_O_TK_Soldier_SL", "CUP_O_TK_Soldier_MG", "CUP_O_TK_Soldier_AR", "CUP_O_TK_Soldier_GL", "CUP_O_TK_Soldier", "CUP_O_TK_Soldier",
         "CUP_O_TK_Soldier_SL", "CUP_O_TK_Soldier_AT", "CUP_O_TK_Soldier_HAT", "CUP_O_TK_Soldier_LAT", "CUP_O_TK_Medic", "CUP_O_TK_Soldier"],
        ["CUP_O_TK_SpecOps_TL", "CUP_O_TK_Spotter", "CUP_O_TK_Sniper", "CUP_O_TK_SpecOps"],
        "CUP_O_BTR80A_TK",
        ["CUP_O_TK_Soldier_SL", "CUP_O_TK_Soldier_MG", "CUP_O_TK_Soldier_GL", "CUP_O_TK_Soldier_AT", "CUP_O_TK_Soldier_LAT", "CUP_O_TK_Soldier", "CUP_O_TK_Medic"],
        ["Барс", "Кинжал", "Буря", "Беркут", "Гюрза"], "n_"]
];

/* crew every driver / gunner / commander seat (no FFV) with units of the group's side */
WALLM_fnc_crew = {
    params ["_veh", "_group", "_class"];
    private _d = _group createUnit [_class, getPosATL _veh, [], 5, "NONE"];
    _d moveInDriver _veh;
    { private _u = _group createUnit [_class, getPosATL _veh, [], 5, "NONE"]; _u moveInTurret [_veh, _x] } forEach (allTurrets [_veh, false]);
};
WALLM_fnc_vehicle = {
    params ["_class", "_pos", "_dir"];
    private _spot = _pos findEmptyPosition [0, 150, _class];
    if (_spot isEqualTo []) then { _spot = _pos };
    private _v = createVehicle [_class, _spot, [], 0, "NONE"];
    _v setDir _dir;
    _v
};
WALLM_fnc_register = {
    params ["_group", "_sideKey", "_squad", "_role", "_callsign", "_icon"];
    _group setGroupIdGlobal [_callsign];
    _group setVariable ["WALLM_squad", _squad, true];
    _group setVariable ["WALLM_side", _sideKey, true];
    _group setVariable ["WALLM_icon", _icon, true];
    _group setVariable ["WALLM_initial", count units _group];
    _group setVariable ["WALLM_shots", 0];
    _group setVariable ["WALLM_kills", 0];
    _group setVariable ["WALLM_contactAt", -1];
    { _x addEventHandler ["Fired", { private _g = group (_this select 0); _g setVariable ["WALLM_shots", (_g getVariable ["WALLM_shots", 0]) + 1] }] } forEach units _group;
    { if (vehicle _x != _x) then { (vehicle _x) setVariable ["WALLM_group", _group] } } forEach units _group;
    if (_role != "") then { [_group, _role] call JLC_fnc_registerGroup };
    WALLM_groups pushBack [_group, _sideKey, _squad, _role];
    ["SPAWN %1 %2 role=%3 units=%4 at %5", [_sideKey, _callsign, [_role, "(в десанте)"] select (_role == ""), count units _group, mapGridPosition leader _group]] call WALLM_fnc_log;
};

{
    _x params ["_key", "_side", "_label", "_tank", "_ifv", "_crew", "_dismount", "_infantry", "_recon", "_btr", "_assault", "_names", "_icon"];
    private _base = _bases get _key;
    private _toCenter = _base getDir _center;
    private _at = { params ["_dist", "_turn"]; _base getPos [_dist, _toCenter + _turn] };

    // 1. armour: 3 tanks with full crews in one group
    private _g = createGroup [_side, true];
    for "_i" from 0 to 2 do {
        private _v = [_tank, [180 + _i * 25, -40 + _i * 40] call _at, _toCenter] call WALLM_fnc_vehicle;
        [_v, _g, _crew] call WALLM_fnc_crew;
        _v addEventHandler ["Fired", { private _g = (_this select 0) getVariable ["WALLM_group", grpNull]; if (!isNull _g) then { _g setVariable ["WALLM_vehShots", (_g getVariable ["WALLM_vehShots", 0]) + 1] } }];
    };
    [_g, _key, "armor", "ARMOR", format ["%1 · %2 (танки)", _label, _names select 0], _icon + "armor"] call WALLM_fnc_register;

    // 2. mechanised: 2 IFVs with crews; each carries a dismount squad (not registered while mounted)
    private _mg = createGroup [_side, true];
    private _pairs = [];
    for "_i" from 0 to 1 do {
        private _v = [_ifv, [120 + _i * 25, 40 + _i * 30] call _at, _toCenter] call WALLM_fnc_vehicle;
        [_v, _mg, _crew] call WALLM_fnc_crew;
        _v addEventHandler ["Fired", { private _g = (_this select 0) getVariable ["WALLM_group", grpNull]; if (!isNull _g) then { _g setVariable ["WALLM_vehShots", (_g getVariable ["WALLM_vehShots", 0]) + 1] } }];
        private _dg = createGroup [_side, true];
        {
            private _u = _dg createUnit [_x, getPosATL _v, [], 5, "NONE"];
            _u moveInCargo _v;
            _u assignAsCargo _v;
        } forEach _dismount;
        _dg addVehicle _v;
        _pairs pushBack [_v, _dg];
    };
    [_mg, _key, "mech", "MECHANIZED", format ["%1 · %2 (БМП)", _label, _names select 1], _icon + "mech_inf"] call WALLM_fnc_register;
    {
        _x params ["_v", "_dg"];
        [_dg, _key, "dismount", "", format ["%1 · %2 десант %3", _label, _names select 1, _forEachIndex + 1], _icon + "inf"] call WALLM_fnc_register;
        WALLM_mech pushBack [_mg, _v, _dg, "mounted", _key, "mech"];
    } forEach _pairs;

    // 3. large mixed infantry group
    private _ig = createGroup [_side, true];
    { _ig createUnit [_x, [60, 0] call _at, [], 20, "FORM"] } forEach _infantry;
    [_ig, _key, "infantry", "INFANTRY", format ["%1 · %2 (пехота)", _label, _names select 2], _icon + "inf"] call WALLM_fnc_register;

    // 4. recon team
    private _rg = createGroup [_side, true];
    { _rg createUnit [_x, [90, 70] call _at, [], 10, "FORM"] } forEach _recon;
    _rg setBehaviour "STEALTH";
    [_rg, _key, "recon", "RECON", format ["%1 · %2 (разведка)", _label, _names select 3], _icon + "recon"] call WALLM_fnc_register;

    // 5. assault detachment: wheeled APC with crew (free-text role ASSAULT) carrying an assault squad
    private _ag = createGroup [_side, true];
    private _bv = [_btr, [150, -90] call _at, _toCenter] call WALLM_fnc_vehicle;
    [_bv, _ag, _crew] call WALLM_fnc_crew;
    _bv addEventHandler ["Fired", { private _g = (_this select 0) getVariable ["WALLM_group", grpNull]; if (!isNull _g) then { _g setVariable ["WALLM_vehShots", (_g getVariable ["WALLM_vehShots", 0]) + 1] } }];
    private _sg = createGroup [_side, true];
    {
        private _u = _sg createUnit [_x, getPosATL _bv, [], 5, "NONE"];
        _u moveInCargo _bv;
        _u assignAsCargo _bv;
    } forEach _assault;
    _sg addVehicle _bv;
    [_ag, _key, "assault", "ASSAULT", format ["%1 · %2 (БТР)", _label, _names select 4], _icon + "motor_inf"] call WALLM_fnc_register;
    [_sg, _key, "assaultSquad", "", format ["%1 · %2 штурмовая группа", _label, _names select 4], _icon + "inf"] call WALLM_fnc_register;
    WALLM_mech pushBack [_ag, _bv, _sg, "mounted", _key, "assault"];
} forEach _armies;
publicVariable "WALLM_groups";

/* the observer (Zeus) starts above the centre, invulnerable and ignored */
{
    if (isPlayer _x || {_x isEqualTo wallm_player}) then {
        private _p = (WALLM_objectives select { (_x select 0) == "center" }) select 0 select 2;
        _x setPosATL [(_p select 0) + 300, (_p select 1) - 300, 0];
    };
} forEach (playableUnits + switchableUnits + [wallm_player]);

/* ---------- 4. story beats ---------- */
WALLM_fnc_act1 = {
    {
        _x params ["_side", "_text"];
        ["act1_recon", _text,
            ["Сначала разведать, потом бить", "Не раскрывать броню раньше времени", "Пехоту везти под бронёй и высаживать вне огня противника"],
            [], ["RECON", "ADVANCE", "HOLD", "DEFEND", "WITHDRAW", "BOARD"], "RETURN_FIRE", _side] call JLC_fnc_setStoryBeat;
    } forEach [
        [west, "Такистан. Две враждебные армии в 5 км к востоку и северу. Разведать их силы и подходы к центру, огонь только в ответ. Сформировать план наступления."],
        [east, "Такистан. Американцы на западе, армия Такистана на севере. Разведать, где их броня, и выбрать направление удара. Огонь только в ответ."],
        [resistance, "Наша земля. Американцы на юго-западе, русские на юго-востоке. Разведать их колонны, удержать базу и подготовить удар по слабейшему."]
    ];
    WALLM_act = 1; publicVariable "WALLM_act";
    ["WALLM_act", ["Акт 1: разведка", "Огонь только в ответ. Стороны ищут противника и строят план."]] remoteExec ["BIS_fnc_showNotification", 0];
    ["ACT 1 recon", []] call WALLM_fnc_log;
};
WALLM_fnc_act2 = {
    {
        _x params ["_side", "_text"];
        ["act2_battle", _text,
            ["Танки поддерживают пехоту огнём", "Десант высаживать на безопасном расстоянии и прикрывать пушкой БМП", "Штурмовая группа на БТР высаживается у цели и штурмует её под огнём КПВТ", "Разведка наводит, а не штурмует"],
            [], [], "", _side] call JLC_fnc_setStoryBeat;
    } forEach [
        [west, "Ограничения сняты. Атаковать по плану: захватить центр, бить там, где враг слабее; штурмовой отряд на БТР берёт ключевую точку."],
        [east, "Наступать. Взять центр и ближайшую к врагу промежуточную высоту, штурмовой отряд на БТР берёт ближайшую высоту."],
        [resistance, "Время удара. Отбросить врага от центра, штурмовой отряд на БТР штурмует центр."]
    ];
    WALLM_act = 2; publicVariable "WALLM_act";
    if (!isNil "JLO_fnc_requestNow") then { [] call JLO_fnc_requestNow };
    ["WALLM_act", ["Акт 2: бой", "Стратегия сформирована. Штурм, оборона, атака."]] remoteExec ["BIS_fnc_showNotification", 0];
    ["ACT 2 battle", []] call WALLM_fnc_log;
};
call WALLM_fnc_act1;

/* ---------- 5. what Luna and Jev decide ---------- */
[missionNamespace, "JLC_strategy", {
    params ["_side", "_posture", "_objectiveId", "_roe", "_purchase", "_assignments", "_summary", "_radio", "_source"];
    private _name = (WALLM_objectives select { (_x select 0) isEqualTo _objectiveId }) param [0, ["", _objectiveId]] select 1;
    WALLM_lastStrategy set [[_side] call JLC_fnc_sideKey, [time, _posture, _name, _roe, _source, _summary]];
    publicVariable "WALLM_lastStrategy";
    ["STRATEGY %1 posture=%2 objective=%3 roe=%4 source=%5 summary=%6 assignments=%7", [[_side] call JLC_fnc_sideKey, _posture, _name, _roe, _source, _summary, _assignments]] call WALLM_fnc_log;
}] call BIS_fnc_addScriptedEventHandler;

[missionNamespace, "JLC_tactic", {
    params ["_group", "_action", "_pos", "_roe", "_behaviour", "_speed", "_confidence", "_source"];
    WALLM_tactics set [_source, (WALLM_tactics getOrDefault [_source, 0]) + 1];
    publicVariable "WALLM_tactics";
    _group setVariable ["WALLM_label", format ["%1: %2 (%3%4)", groupId _group, _action, _source, if (_confidence > 0) then { format [" %1", _confidence] } else { "" }], true];
    _group setVariable ["WALLM_action", _action];
    if (_pos isEqualType [] && {count _pos >= 2}) then { _group setVariable ["WALLM_target", _pos] };
    ["TACTIC %1 %2 action=%3 pos=%4 roe=%5 behaviour=%6 speed=%7 conf=%8 source=%9", [_group getVariable ["WALLM_side", ""], groupId _group, _action, if (_pos isEqualType [] && {count _pos >= 2}) then { mapGridPosition _pos } else { "-" }, _roe, _behaviour, _speed, _confidence, _source]] call WALLM_fnc_log;
}] call BIS_fnc_addScriptedEventHandler;

WALLM_lastDirective = createHashMap;
[missionNamespace, "JLO_directive", {
    params ["_side", "_id", "_phase", "_priority", "_avoid", "_aggression", "_reserve", "_guidance", "_headline", "_source"];
    WALLM_lastDirective set [[_side] call JLC_fnc_sideKey, [time, _phase, _priority, _source]];
    publicVariable "WALLM_lastDirective";
    ["DIRECTIVE %1 phase=%2 priority=%3 aggression=%4 source=%5 headline=%6", [[_side] call JLC_fnc_sideKey, _phase, _priority, _aggression, _source, _headline]] call WALLM_fnc_log;
}] call BIS_fnc_addScriptedEventHandler;

/* kills and losses per squad */
addMissionEventHandler ["EntityKilled", {
    params ["_unit", "_killer", "_instigator"];
    if !(_unit isKindOf "CAManBase" || {_unit isKindOf "AllVehicles"}) exitWith {};
    private _who = if (isNull _instigator) then { _killer } else { _instigator };
    private _kg = group _who;
    if (!isNull _kg && {!isNil { _kg getVariable "WALLM_squad" }} && {side _kg != side group _unit}) then { _kg setVariable ["WALLM_kills", (_kg getVariable ["WALLM_kills", 0]) + 1] };
    private _vg = _unit getVariable ["WALLM_group", group _unit];
    if (!isNull _vg && {!isNil { _vg getVariable "WALLM_squad" }}) then {
        ["KILLED %1 %2 (%3) by %4 at %5", [_vg getVariable ["WALLM_side", ""], groupId _vg, typeOf _unit, if (isNull _kg) then { "?" } else { groupId _kg }, mapGridPosition _unit]] call WALLM_fnc_log;
    };
}];

/* ---------- 6. dismount: IFV infantry leaves at a safe distance ---------- */
WALLM_fnc_hostileKnown = {
    params ["_group", "_pos", "_radius"];
    (_pos nearEntities [["CAManBase", "LandVehicle"], _radius]) select {
        alive _x && {private _s = side group _x; _s in [west, east, resistance] && {_s != side _group}} && {(_group knowsAbout _x) >= 1.5}
    }
};
[] spawn {
    while { true } do {
        sleep 3;
        {
            _x params ["_mg", "_veh", "_dg", "_state", "_key", "_kind"];
            if (_state == "mounted" && {(units _dg) findIf { alive _x } >= 0}) then {
                private _target = _mg getVariable ["WALLM_target", []];
                if (_target isEqualTo [] && {(waypoints _mg) isNotEqualTo []}) then { _target = waypointPosition [_mg, currentWaypoint _mg] };
                private _distTarget = if (count _target >= 2) then { _veh distance2D _target } else { 1e6 };
                private _enemies = [_mg, getPosATL _veh, 900] call WALLM_fnc_hostileKnown;
                private _nearest = if (_enemies isEqualTo []) then { -1 } else { selectMin (_enemies apply { _x distance2D _veh }) };
                private _reason = call {
                    if (!alive _veh || {!canMove _veh}) exitWith { "машина подбита" };
                    if (damage _veh > 0.5) exitWith { "машина повреждена" };
                    if !(WALLM_dismountScript) exitWith { "" };
                    if (_nearest >= 0 && {_nearest < 600}) exitWith { "противник ближе 600 м" };
                    if (_distTarget < WALLM_dismountDist && {_distTarget > 1}) exitWith { "рубеж высадки до цели" };
                    ""
                };
                if (_reason != "") then {
                    { unassignVehicle _x; moveOut _x } forEach ((units _dg) select { alive _x && {vehicle _x == _veh} });
                    _dg leaveVehicle _veh;
                    _x set [3, "dismounted"];
                    [_dg, ["INFANTRY", "ASSAULT"] select (_kind == "assault")] call JLC_fnc_registerGroup;
                    _dg setVariable ["WALLM_dismountAt", time];
                    private _goal = if (_nearest >= 0) then { getPosATL (_enemies select 0) } else { _target };
                    if (count _goal >= 2) then {
                        private _wp = _dg addWaypoint [_goal, 30];
                        _wp setWaypointType "SAD";
                        _dg setBehaviour "COMBAT";
                    };
                    ["DISMOUNT %1 %2 from %3: %4; to target %5 m, nearest known enemy %6 m", [_key, groupId _dg, typeOf _veh, _reason, round _distTarget, round _nearest]] call WALLM_fnc_log;
                };
            };
        } forEach WALLM_mech;
    };
};

/* ---------- 7. behaviour journal every 30 s ---------- */
[] spawn {
    while { true } do {
        sleep 30;
        {
            _x params ["_g", "_key", "_squad", "_role"];
            private _alive = (units _g) select { alive _x };
            if (_alive isNotEqualTo []) then {
                private _lead = leader _g;
                private _known = (_lead targets [true, 3000]) select { side group _x in [west, east, resistance] && {side group _x != side _g} };
                private _nearest = if (_known isEqualTo []) then { -1 } else { round selectMin (_known apply { _x distance2D _lead }) };
                if (_nearest >= 0 && {(_g getVariable ["WALLM_contactAt", -1]) < 0}) then {
                    _g setVariable ["WALLM_contactAt", time];
                    ["CONTACT %1 %2 first contact at %3 s, %4 targets, nearest %5 m", [_key, groupId _g, round time, count _known, _nearest]] call WALLM_fnc_log;
                };
                private _support = "";
                if (_squad == "armor") then {
                    private _inf = (WALLM_groups select { (_x select 1) == _key && {(_x select 2) == "infantry"} }) select 0 select 0;
                    if ((units _inf) findIf { alive _x } >= 0) then { _support = format [" toInfantry=%1m", round (_lead distance2D leader _inf)] };
                };
                if (_squad in ["mech", "assault"]) then {
                    private _row = WALLM_mech select { (_x select 0) == _g && {(_x select 3) == "dismounted"} };
                    if (_row isNotEqualTo []) then { _support = format [" toDismount=%1m", round (_lead distance2D leader ((_row select 0) select 2))] };
                };
                ["STATE %1 %2 squad=%3 alive=%4/%5 mounted=%6 behaviour=%7 combat=%8 action=%9 pos=%10 knownEnemies=%11 nearest=%12m shots=%13 vehShots=%14 kills=%15%16", [
                    _key, groupId _g, _squad, count _alive, _g getVariable ["WALLM_initial", 0], vehicle _lead != _lead, behaviour _lead, combatMode _g,
                    _g getVariable ["WALLM_action", "-"], mapGridPosition _lead, count _known, _nearest,
                    _g getVariable ["WALLM_shots", 0], _g getVariable ["WALLM_vehShots", 0], _g getVariable ["WALLM_kills", 0], _support]] call WALLM_fnc_log;
            };
        } forEach WALLM_groups;
    };
};

/* group markers follow the leaders and show the last decision */
[] spawn {
    while { true } do {
        {
            _x params ["_g"];
            if ((units _g) findIf { alive _x } >= 0) then {
                private _id = "wallm_grp_" + str _forEachIndex;
                if ((markerShape _id) isEqualTo "") then {
                    createMarker [_id, getPosATL leader _g];
                    _id setMarkerType (_g getVariable ["WALLM_icon", "mil_dot"]);
                };
                _id setMarkerPos (getPosATL leader _g);
                _id setMarkerText (_g getVariable ["WALLM_label", groupId _g]);
            };
        } forEach WALLM_groups;
        sleep 3;
    };
};

/* ---------- 8. capture, acts, summary, end ---------- */
[] spawn {
    private _summaryAt = 300;
    while { true } do {
        sleep 10;
        private _counts = createHashMapFromArray [["WEST", 0], ["EAST", 0], ["GUER", 0]];
        {
            _x params ["_id", "_name", "_pos"];
            private _near = (_pos nearEntities [["CAManBase", "Car", "Tank"], 200]) select { alive _x && {side group _x in [west, east, resistance]} };
            private _here = createHashMapFromArray [["WEST", { side group _x isEqualTo west } count _near], ["EAST", { side group _x isEqualTo east } count _near], ["GUER", { side group _x isEqualTo resistance } count _near]];
            private _present = (keys _here) select { (_here get _x) > 0 };
            private _owner = [_id] call WALLM_fnc_owner;
            private _new = if (count _present == 1) then { _present select 0 } else { _owner };
            if !(_new isEqualTo _owner) then {
                [_id, _new] call JLC_fnc_setObjectiveOwner;
                [_id] call WALLM_fnc_paint;
                ["WALLM_capture", [format ["%1: %2", _name, (createHashMapFromArray [["WEST", "США"], ["EAST", "РФ"], ["GUER", "Армия Такистана"]]) get _new]]] remoteExec ["BIS_fnc_showNotification", 0];
                ["CAPTURE %1 %2 -> %3 at %4 s", [_id, _name, _new, round time]] call WALLM_fnc_log;
            };
            if (_new in _counts) then { _counts set [_new, (_counts get _new) + 1] };
        } forEach WALLM_objectives;

        if (WALLM_act == 1 && {time >= WALLM_act1}) then { call WALLM_fnc_act2 };
        if (time >= _summaryAt || {time >= WALLM_limit}) then {
            _summaryAt = _summaryAt + 300;
            {
                _x params ["_g", "_key", "_squad"];
                ["SUMMARY %1 %2 squad=%3 alive=%4/%5 shots=%6 vehShots=%7 kills=%8 firstContact=%9s dismountAt=%10s", [
                    _key, groupId _g, _squad, { alive _x } count units _g, _g getVariable ["WALLM_initial", 0],
                    _g getVariable ["WALLM_shots", 0], _g getVariable ["WALLM_vehShots", 0], _g getVariable ["WALLM_kills", 0],
                    round (_g getVariable ["WALLM_contactAt", -1]), round (_g getVariable ["WALLM_dismountAt", -1])]] call WALLM_fnc_log;
            } forEach WALLM_groups;
            ["SUMMARY objectives WEST %1 EAST %2 GUER %3 tactics %4", [_counts get "WEST", _counts get "EAST", _counts get "GUER", WALLM_tactics]] call WALLM_fnc_log;
        };
        if (time >= WALLM_limit) exitWith { "WALLM_End" call BIS_fnc_endMissionServer };
    };
};
