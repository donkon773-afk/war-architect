/*
    AWX_fnc_buildObjActions  (every client, JIP on the key object; from AWX_fnc_buildFinish)
    Actions on a completed structure for players of the scenario side within 25 m:
    production buildings "<name>: заказать…" (AWX_fnc_buildOrder), a FOB "Возрождаться на
    этой ПБ", every structure "Демонтировать" (half of the cost back, confirmation).

    Arguments: 0 <OBJECT> key object, 1 <NUMBER> site id, 2 <STRING> structure id
*/
params [["_key", objNull, [objNull]], ["_id", -1, [0]], ["_type", "", [""]]];
if (!hasInterface || {isNull _key}) exitWith {};
[_key, _id, _type] spawn {
    params ["_key", "_id", "_type"];
    waitUntil { sleep 1; !isNull player && {!isNil "initClientDone"} };
    if (isNull _key || {!([player] call AWX_fnc_isPlayerFactionUnit)}) exitWith {};
    private _label = [_type] call AWX_fnc_buildLabel;
    private _cond = "alive _target && {(_this distance _target) < 25} && {vehicle _this == _this} && {[_this] call AWX_fnc_isPlayerFactionUnit}";
    if (_type in ["barracks", "lightDepot", "heavyDepot", "hangar", "helipad"]) then {
        _key addAction [format ["<t color='#9fd86b'>%1: заказать…</t>", _label], { (_this select 3) spawn AWX_fnc_buildOrder }, [_id, _type], 1.5, true, true, "", _cond, 25];
    };
    if (_type == "fob") then {
        _key addAction ["<t color='#9fd86b'>Возрождаться на этой ПБ</t>", {
            AWX_respawnSite = _this select 3;
            ["Строительство", "Точка возрождения: эта передовая база."] call A3A_fnc_customHint;
        }, _id, 1.4, false, true, "", _cond, 25];
    };
    _key addAction [format ["<t color='#c9a36b'>Демонтировать: %1</t>", _label], {
        params ["", "_caller", "", "_id"];
        private _ok = [parseText "Демонтировать постройку? Вернётся половина стоимости.", "Строительство", "Демонтировать", "Отмена"] call BIS_fnc_guiMessage;
        if (_ok isEqualType true && {_ok}) then { [_id, "dismantle", _caller] remoteExecCall ["AWX_fnc_buildRemove", 2] };
    }, _id, 0.4, false, true, "", "alive _target && {(_this distance _target) < 12} && {[_this] call AWX_fnc_isPlayerFactionUnit}", 12];
};
