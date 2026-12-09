/*
    A38_fnc_sofActClient — the client side of Act I (spawned once from initPlayerLocal.sqf).

    A player without a profile at his first readiness is new: after A38_fnc_sofApply gives him one he gets
    the prologue once, a window with pages on RscDisplayEmpty like A38_fnc_sofChoose. A returning player
    has the profile from the start and reads the same text in the diary. The rest of the time this thread
    keeps the combat mode of the group and the diary in step with what the server publishes.
*/
if (!hasInterface || {isRemoteExecuted && {remoteExecutedOwner != 2}}) exitWith {};
disableSerialization;
waitUntil { sleep 1; !isNull player && {player getVariable ["A38_sofReady", false]} };
// A campaign that never had the Act (A38_ACT_CLOSE, nothing played) does not get its prologue.
private _untold = (((missionNamespace getVariable ["A38_ACT_BEATS", []]) param [0, []]) findIf { (_x find "ACT_CLOSED:0:") == 0 }) >= 0;
private _pending = (missionNamespace getVariable ["A38_SOF_ORIGIN", ""]) == "" && {(["A38_QA", 0] call BIS_fnc_getParamValue) == 0} && {!_untold};

private _show = {
    private _pages = [["", "GUR"] select (A38_SOF_ORIGIN == "UA")] call A38_fnc_sofActPrologue;
    private _d = (findDisplay 46) createDisplay "RscDisplayEmpty";
    if (isNull _d) exitWith { false };
    private _w = 0.66 * safeZoneW;
    private _h = 0.60 * safeZoneH;
    private _left = safeZoneX + (safeZoneW - _w) / 2;
    private _top = safeZoneY + (safeZoneH - _h) / 2;
    private _layout = {
        params ["_cls", "_id", "_x", "_y", "_width", "_height"];
        private _ctrl = _d ctrlCreate [_cls, _id];
        _ctrl ctrlSetPosition [_left + _x * _w, _top + _y * _h, _width * _w, _height * _h];
        _ctrl ctrlCommit 0;
        _ctrl
    };
    private _bg = ["RscText", 38120, 0, 0, 1, 1] call _layout;
    _bg ctrlSetBackgroundColor [0.025, 0.042, 0.045, 0.97];
    ["RscText", 38121, 0.035, 0.03, 0.93, 0.10] call _layout;
    ["RscStructuredText", 38122, 0.035, 0.15, 0.93, 0.65] call _layout;
    private _back = ["RscButton", 38123, 0.04, 0.84, 0.30, 0.11] call _layout;
    private _next = ["RscButton", 38124, 0.66, 0.84, 0.30, 0.11] call _layout;
    _back ctrlSetText "НАЗАД";
    _d setVariable ["A38_pages", _pages];
    _d setVariable ["A38_page", 0];
    _d setVariable ["A38_draw", {
        params ["_d"];
        private _pages = _d getVariable "A38_pages";
        private _page = _d getVariable "A38_page";
        (_pages select _page) params ["_title", "_text"];
        (_d displayCtrl 38121) ctrlSetText _title;
        (_d displayCtrl 38122) ctrlSetStructuredText parseText format ["<t size='1.05'>%1</t>", _text];
        (_d displayCtrl 38123) ctrlEnable (_page > 0);
        (_d displayCtrl 38124) ctrlSetText (["ДАЛЬШЕ", "К ДЕЛУ"] select (_page >= count _pages - 1));
    }];
    _back ctrlAddEventHandler ["ButtonClick", {
        private _d = ctrlParent (_this select 0);
        _d setVariable ["A38_page", ((_d getVariable "A38_page") - 1) max 0];
        [_d] call (_d getVariable "A38_draw");
    }];
    _next ctrlAddEventHandler ["ButtonClick", {
        private _d = ctrlParent (_this select 0);
        private _page = (_d getVariable "A38_page") + 1;
        if (_page >= count (_d getVariable "A38_pages")) then {
            _d closeDisplay 1;
        } else {
            _d setVariable ["A38_page", _page];
            [_d] call (_d getVariable "A38_draw");
        };
    }];
    [_d] call (_d getVariable "A38_draw");
    true
};

while { true } do {
    if (_pending && {(missionNamespace getVariable ["A38_SOF_ORIGIN", ""]) != ""}
        && {alive player} && {!dialog} && {!visibleMap} && {!isNull findDisplay 46}) then {
        if (call _show) then { _pending = false; };
    };
    [] call A38_fnc_sofActRoe;
    [] call A38_fnc_sofActDiary;
    // setName is local: a named soldier of the group takes his name here too.
    {
        private _given = _x getVariable ["A38_sofName", ""];
        if (_given != "" && {alive _x} && {name _x != _given}) then {
            private _parts = _given splitString " ";
            _x setName [_given, _parts param [0, ""], _parts param [1, ""]];
        };
    } forEach units group player;
    sleep 5;
};
