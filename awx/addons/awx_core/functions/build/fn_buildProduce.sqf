/*
    AWX_fnc_buildProduce  (server; clients remoteExecCall it from AWX_fnc_buildOrder)
    An order at a production building. The server rebuilds the building's catalogue
    (AWX_fnc_buildCatalog) and accepts only an entry of it, resolves the tiered group for
    the current war tier (SCRT_fnc_unit_getTiered / unit_flattenTier, as A3U does), runs
    AWX_fnc_produceGate (reach, cooldown Build.produceCooldown, caps Build.infantryCap /
    Build.vehicleCap, A3U "attack" pool), charges the pool and spawns AWX_fnc_buildDeliver.

    Arguments: 0 <NUMBER> site id, 1 <STRING> kind, 2 <STRING> payload, 3 <STRING> mode,
               4 <OBJECT> player, 5 <NUMBER> drop point id (mode "drop")
*/
params [["_id", -1, [0]], ["_kind", "", [""]], ["_payload", "", [""]], ["_mode", "", [""]], ["_caller", objNull, [objNull]], ["_dropId", -1, [0]]];
if (!isServer || {isNil "AWX_buildSites"}) exitWith {};
private _reply = { params ["_text"]; if (!isNull _caller) then { ["Заказ", _text] remoteExecCall ["A3A_fnc_customHint", _caller] } };
if (isNull _caller || {!([_caller] call AWX_fnc_isPlayerFactionUnit)}) exitWith {};
private _i = AWX_buildSites findIf { (_x select 0) == _id };
if (_i < 0) exitWith { ["Отказ: постройка не найдена."] call _reply };
private _site = AWX_buildSites select _i;
_site params ["", "_type", "", "", "_state", "_key"];
if (_state != "done" || {!alive _key}) exitWith { ["Отказ: постройка не готова или уничтожена."] call _reply };

private _side = call AWX_fnc_playerSideValue;
private _faction = missionNamespace getVariable [["A3A_faction_occ", "A3A_faction_inv"] select (_side == Invaders), createHashMap];
private _entry = ([_type, _side] call AWX_fnc_buildCatalog) select { (_x select 1) == _kind && {(_x select 2) == _payload} && {(_x select 4) == _mode} };
private _known = _entry isNotEqualTo [];
private _label = if (_known) then { (_entry select 0) select 0 } else { _payload };

// what exactly is ordered
private _units = [];
if (_known && {_kind == "unit"}) then { _units = [[_faction getOrDefault [_payload, []]] call SCRT_fnc_unit_getTiered] };
if (_known && {_kind == "squad"}) then {
    _units = if (_payload in ["groupsTierSmall", "groupsTierMedium", "groupsTierSquads"]) then {
        selectRandom ([_faction, _payload] call SCRT_fnc_unit_flattenTier)
    } else {
        [_faction getOrDefault [_payload, []]] call SCRT_fnc_unit_getTiered
    };
    if (isNil "_units" || {!(_units isEqualType [])}) then { _units = [] };
};
_units = _units select { _x isEqualType "" && {_x != ""} };
private _adds = [count _units, 1] select (_kind == "vehicle");
private _cost = call {
    if (!_known) exitWith { 0 };
    if (_kind == "vehicle") exitWith { (_entry select 0) select 3 };
    ([["Build", "unitCost"], 10] call AWX_fnc_cfg) * count _units
};

private _drop = [];
if (_mode == "drop") then {
    private _d = (missionNamespace getVariable ["AWX_buildDrops", []]) findIf { (_x select 0) == _dropId && {(_x select 2) > serverTime} && {(_x select 3) > 0} };
    if (_d >= 0) then { _drop = AWX_buildDrops select _d };
};
if (_mode == "drop" && {_drop isEqualTo []}) exitWith { [format ["Отказ: %1.", ["noUses"] call AWX_fnc_buildReason]] call _reply };

AWX_buildProduced = AWX_buildProduced select { alive _x };
private _infantry = { _x isKindOf "CAManBase" } count AWX_buildProduced;
private _vehicles = (count AWX_buildProduced) - _infantry;
private _cap = if (_kind == "vehicle") then { [["Build", "vehicleCap"], 12] call AWX_fnc_cfg } else { [["Build", "infantryCap"], 24] call AWX_fnc_cfg };
private _minTier = if (_kind == "vehicle" && {_payload isKindOf "Plane"}) then { [["Build", "airMinTier"], 4] call AWX_fnc_cfg } else { 1 };
private _gate = [
    _known && {_kind == "vehicle" || {_units isNotEqualTo []}},
    (_caller distance _key) <= 40,
    missionNamespace getVariable ["tierWar", 1], _minTier,
    ((_site select 11) + ([["Build", "produceCooldown"], 20] call AWX_fnc_cfg)) - serverTime,
    [_infantry, _vehicles] select (_kind == "vehicle"), _cap, _adds,
    ([_side, "produce"] call AWX_fnc_buildPool) select 1, _cost
] call AWX_fnc_produceGate;
if !(_gate select 0) exitWith { [format ["%1 — отказ: %2.", _label, [_gate select 1] call AWX_fnc_buildReason]] call _reply };

if (_cost > 0) then { [-_cost, _side, "attack"] call A3A_fnc_addEnemyResources };
_site set [11, serverTime];
if (_mode == "drop") then {
    _drop set [3, (_drop select 3) - 1];
    [_drop] call AWX_fnc_dropMarker;
    publicVariable "AWX_buildDrops";
};
[_kind, _payload, _units, _mode, _key, _type, _caller, _side, [[], _drop select 1] select (_drop isNotEqualTo [])] spawn AWX_fnc_buildDeliver;
["build: %1 ordered %2 %3 (%4) at %5, cost %6", name _caller, _kind, _payload, _mode, _id, _cost] call AWX_fnc_log;
[format ["%1: заказ принят, списано %2 ресурсов атаки.", _label, round _cost]] call _reply;
