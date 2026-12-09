/*
    AWX_fnc_buildOrder  (client, scheduled; action "<building>: заказать…")
    Order menu of a production building (AWX_fnc_buildCatalog). Paradrop orders ask for an
    active drop point. The server re-checks everything (AWX_fnc_buildProduce).

    Arguments: 0 <NUMBER> site id, 1 <STRING> structure id
*/
params [["_id", -1, [0]], ["_type", "", [""]]];
if (!hasInterface) exitWith {};
private _side = call AWX_fnc_playerSideValue;
private _catalog = [_type, _side] call AWX_fnc_buildCatalog;
if (_catalog isEqualTo []) exitWith { ["Заказ", "Фракция стороны не даёт ничего для этой постройки."] call A3A_fnc_customHint };
private _pick = [format ["%1: заказ", [_type] call AWX_fnc_buildLabel], _catalog apply { [format ["%1 — ≈%2 ресурсов атаки", _x select 0, round (_x select 3)], true, ""] }] call AWX_fnc_buildPick;
if (_pick < 0) exitWith {};
(_catalog select _pick) params ["", "_kind", "_payload", "", "_mode"];
private _dropId = -1;
if (_mode == "drop") then {
    private _drops = (missionNamespace getVariable ["AWX_buildDrops", []]) select { (_x select 3) > 0 };
    if (_drops isEqualTo []) exitWith {};
    private _d = ["Десант: точка сброса", _drops apply { [format ["Точка %1 · квадрат %2 · прыжков %3", _x select 0, mapGridPosition (_x select 1), _x select 3], true, ""] }] call AWX_fnc_buildPick;
    if (_d >= 0) then { _dropId = (_drops select _d) select 0 };
};
if (_mode == "drop" && {_dropId < 0}) exitWith { ["Заказ", "Нет активной точки сброса: назначьте её в штабе стороны (база или ПБ)."] call A3A_fnc_customHint };
[_id, _kind, _payload, _mode, player, _dropId] remoteExecCall ["AWX_fnc_buildProduce", 2];
