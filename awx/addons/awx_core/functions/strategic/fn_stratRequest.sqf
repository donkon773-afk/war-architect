/*
    AWX_fnc_stratRequest  (server; clients remoteExec it)
    One strategic strike order from the AI loop (AWX_fnc_stratLoop) or from a player of
    the player-as-faction variant (AWX_fnc_stratTarget). Checks, in this order:
    - player orders: Strategic.playerStrikes = 1, the caller plays the side
      (AWX_fnc_isPlayerFactionUnit), stands within 1.5 x playerStrikeRadius of the base;
    - the point is on the map and no unit friendly to the side is within 400 m;
    - AWX_fnc_stratGate: feature enabled, tierWar >= strikeMinTier, side-wide cooldown and
      per-hour cap of this kind, cost covered by A3A_resourcesAttackOcc/Inv.
    Then dispatches AWX_fnc_stratTu95 / AWX_fnc_stratLaunch, charges the cost through
    A3A_fnc_addEnemyResources [-cost, side, "attack"] and, like A3U supports, lets rebels
    intercept the call (A3A_fnc_showInterceptedSetupCall, reveal 0.5).

    Arguments: 0 <SIDE>, 1 <STRING> "tu95" | "cruise" | "ballistic", 2 <ARRAY> target pos,
               3 <OBJECT> calling player (objNull for AI), 4 <STRING> label
    Return: <STRING> "" when dispatched, otherwise the reason (Russian)
*/
params [["_side", sideUnknown, [sideUnknown]], ["_kind", "", [""]], ["_pos", [], [[]]], ["_caller", objNull, [objNull]], ["_label", "", [""]]];
if (!isServer) exitWith { _this remoteExecCall ["AWX_fnc_stratRequest", 2]; "" };
private _reply = {
    params ["_text"];
    if (!isNull _caller && {isPlayer _caller}) then { ["Стратегический удар", _text] remoteExecCall ["A3A_fnc_customHint", _caller] };
};
private _index = ["tu95", "cruise", "ballistic"] find _kind;
if (_index < 0 || {count _pos < 2} || {!(_side in [Occupants, Invaders])}) exitWith { "неверный запрос" };
private _prefix = ["tu95", "missile", "ballistic"] select _index;
private _feature = ["tu95", "missiles", "ballistic"] select _index;
private _name = ["Ту-95 (Х-555)", "крылатая ракета", "баллистическая ракета"] select _index;
_pos = [_pos select 0, _pos select 1, 0];

private _refusal = call {
    if (_pos select 0 < 0 || {_pos select 1 < 0} || {_pos select 0 > worldSize} || {_pos select 1 > worldSize}) exitWith { "цель вне карты" };
    if (!isNull _caller) exitWith {
        if (([["Strategic", "playerStrikes"], 0] call AWX_fnc_cfg) != 1) exitWith { "удары игрока выключены в сценарии" };
        if !([_caller] call AWX_fnc_isPlayerFactionUnit) exitWith { "только игрок стороны сценария" };
        if (side group _caller != _side) exitWith { "сторона не совпадает" };
        private _base = [["PlayerFaction", "baseMarker"], ""] call AWX_fnc_cfg;
        private _radius = ([["Strategic", "playerStrikeRadius"], 300] call AWX_fnc_cfg) * 1.5;
        if (_base != "" && {(_caller distance2D markerPos _base) > _radius}) exitWith { "приказ отдаётся только на базе" };
        ""
    };
    ""
};
if (_refusal == "") then {
    private _near = (_pos nearEntities [["CAManBase", "LandVehicle", "StaticWeapon"], 400]) findIf {
        alive _x && {private _s = side group effectiveCommander _x; _s == _side || {(_side getFriend _s) >= 0.6 && {_s != civilian}}}
    };
    if (_near >= 0) then { _refusal = "рядом с целью свои или союзные войска (ближе 400 м)" };
};
if (_refusal != "") exitWith { [format ["Отказ: %1.", _refusal]] call _reply; _refusal };

if (isNil "AWX_stratLog") then { AWX_stratLog = createHashMap };
if (isNil "AWX_stratStruck") then { AWX_stratStruck = createHashMap };
private _key = format ["%1_%2", _side, _kind];
private _times = (AWX_stratLog getOrDefault [_key, []]) select { serverTime - _x < 3600 };
private _last = if (_times isEqualTo []) then { -1 } else { selectMax _times };
private _cost = [_side, _prefix + "Cost", [600, 300, 400] select _index] call AWX_fnc_stratCfg;
private _pool = [missionNamespace getVariable ["A3A_resourcesAttackOcc", 0], missionNamespace getVariable ["A3A_resourcesAttackInv", 0]] select (_side == Invaders);
private _gate = [
    serverTime, _last,
    [_side, _prefix + "Cooldown", [1200, 900, 1200] select _index] call AWX_fnc_stratCfg,
    count _times,
    [_side, ["tu95PerHour", "missilesPerHour", "ballisticPerHour"] select _index, [2, 3, 2] select _index] call AWX_fnc_stratCfg,
    _pool, _cost,
    missionNamespace getVariable ["tierWar", 1],
    [_side, "strikeMinTier", 3] call AWX_fnc_stratCfg,
    [_side, _feature] call AWX_fnc_stratEnabled
] call AWX_fnc_stratGate;
if !(_gate select 0) exitWith {
    private _text = createHashMapFromArray [["disabled", "этот вид удара выключен в сценарии"], ["tier", "недостаточный уровень войны"], ["cooldown", "пусковые ещё перезаряжаются"], ["hourly", "исчерпан лимит ударов за час"], ["budget", format ["не хватает ресурсов атаки (нужно %1, есть %2)", round _cost, round _pool]]];
    private _reason = _text getOrDefault [_gate select 1, _gate select 1];
    [format ["Отказ (%1): %2.", _name, _reason]] call _reply;
    _reason
};

private _error = if (_kind == "tu95") then { [_side, _pos, _label] call AWX_fnc_stratTu95 } else { [_side, _kind, _pos, _label] call AWX_fnc_stratLaunch };
if (_error != "") exitWith {
    ["strategic: %1 %2 for %3 not dispatched: %4", _side, _kind, _label, _error] call AWX_fnc_log;
    [format ["Отказ (%1): %2.", _name, _error]] call _reply;
    _error
};
[-_cost, _side, "attack"] call A3A_fnc_addEnemyResources;
_times pushBack serverTime;
AWX_stratLog set [_key, _times];
if (_label != "") then { AWX_stratStruck set [_label, serverTime] };
[0.5, _side, "CRUISEMISSILE", _pos, 300] spawn A3A_fnc_showInterceptedSetupCall;
["strategic: %1 ordered %2 on %3 at %4 (cost %5, by %6)", _side, _kind, _label, _pos, _cost, [name _caller, "AI"] select isNull _caller] call AWX_fnc_log;
[format ["%1: приказ принят, цель %2. Списано %3 ресурсов атаки.", _name, mapGridPosition _pos, round _cost]] call _reply;
""
