/*
    AWX_fnc_buildMenu  (client, scheduled; action "Строительство…" of AWX_fnc_buildPlayer)
    Lists the enabled structures with cost, build time, count/limit and whether they can
    be placed 15 m in front of the player now (AWX_fnc_buildInfo); the choice starts the
    placement ghost (AWX_fnc_buildPlace).
*/
if (!hasInterface || {!isNil "AWX_placing"}) exitWith {};
private _side = call AWX_fnc_playerSideValue;
private _here = player getPos [15, getDir player];
private _ids = [];
private _items = [];
{
    _x params ["_id", "_label", "_rule"];
    if (([_id, "enabled"] call AWX_fnc_buildTypeCfg) == 1) then {
        private _info = [_id, _here, _side, false] call AWX_fnc_buildInfo;
        private _count = { (_x select 1) == _id && {(_x select 4) in ["site", "done"]} } count (missionNamespace getVariable ["AWX_buildPublic", []]);
        private _where = (createHashMapFromArray [["area", "база / ПБ / своя военная зона"], ["airport", "свой аэродром"], ["fob", "вдали от врага"], ["field", "где угодно вдали от врага"], ["road", "у дороги вдали от врага"]]) getOrDefault [_rule, _rule];
        _ids pushBack _id;
        _items pushBack [
            format ["%1 — %2 ресурсов, %3 с · %4/%5 · %6", _label, round (_info select 2), round ([_id, "time"] call AWX_fnc_buildTypeCfg), _count, [_id, "limit"] call AWX_fnc_buildTypeCfg, _where],
            _info select 0,
            ["Здесь можно строить.", "Здесь сейчас нельзя: " + ([_info select 1] call AWX_fnc_buildReason)] select !(_info select 0)
        ];
    };
} forEach (call AWX_fnc_buildTypes);
if (_items isEqualTo []) exitWith { ["Строительство", "В сценарии не включена ни одна постройка."] call A3A_fnc_customHint };
private _pick = ["Строительство: выберите постройку", _items] call AWX_fnc_buildPick;
if (_pick < 0) exitWith {};
[_ids select _pick] spawn AWX_fnc_buildPlace;
