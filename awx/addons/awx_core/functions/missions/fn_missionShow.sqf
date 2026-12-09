/*
    AWX_fnc_missionShow  (client; from AWX_fnc_missionOffers)
    Menu of the officer: the offers (kind, target, distance, reward; the tooltip carries the
    task text), "Обновить список" and, with active missions, "Мои задания: отказаться…".
    Taking an offer calls AWX_fnc_missionAccept on the server; giving up asks for confirmation
    and calls AWX_fnc_missionAbandon.

    Arguments: 0 <ARRAY> offers [id, kind, label, reward, km, need, text], 1 <ARRAY> active [id, kind, label, progress, seconds left]
*/
params [["_offers", [], [[]]], ["_active", [], [[]]]];
if (!canSuspend) exitWith { _this spawn AWX_fnc_missionShow };
if (!hasInterface || {!isNil "AWX_missionMenuOpen"}) exitWith {};
AWX_missionMenuOpen = true;
private _items = [];
private _acts = [];
private _kinds = call AWX_fnc_missionTypes;
{
    _x params ["_id", "_type", "_label", "_reward", "_km", "_need", "_text"];
    private _name = ((_kinds select { (_x select 0) == _type }) select 0) select 1;
    _items pushBack [format ["%1 · %2 — %3 км, награда %4", _name, _label, _km, _reward], true, _text];
    _acts pushBack ["accept", _id];
} forEach _offers;
if (_offers isEqualTo []) then { _items pushBack ["Сейчас заданий нет (обновите список позже)", false, ""]; _acts pushBack ["none", 0] };
_items pushBack ["Обновить список заданий", true, ""];
_acts pushBack ["refresh", 0];
if (_active isNotEqualTo []) then {
    _items pushBack [format ["Мои задания (%1): посмотреть, отказаться…", count _active], true, ""];
    _acts pushBack ["mine", 0];
};

private _pick = ["Офицер по заданиям", _items] call AWX_fnc_buildPick;
AWX_missionMenuOpen = nil;
if (_pick < 0) exitWith {};
(_acts select _pick) params ["_what", "_arg"];
switch (_what) do {
    case "accept": { [_arg, player] remoteExec ["AWX_fnc_missionAccept", 2] };
    case "refresh": { [player, true] remoteExec ["AWX_fnc_missionOffers", 2] };
    case "mine": {
        private _list = _active apply { _x params ["_id", "_type", "_label", "_progress", "_left"]; [format ["%1 — %2 · осталось %3 мин", _label, _progress, ceil (_left / 60)], true, "Выберите задание, чтобы отказаться от него"] };
        private _m = ["Мои задания: выбор — отказаться", _list] call AWX_fnc_buildPick;
        if (_m >= 0) then {
            private _ok = [parseText "Отказаться от задания? Награды не будет.", "Задания", "Отказаться", "Назад"] call BIS_fnc_guiMessage;
            if (_ok isEqualType true && {_ok}) then { [(_active select _m) select 0, player] remoteExec ["AWX_fnc_missionAbandon", 2] };
        };
    };
};
