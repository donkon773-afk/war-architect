[] spawn {
    waitUntil {uiSleep 0.5; !isNull findDisplay 46 && {alive player} && {missionNamespace getVariable ["A38_READY", false]}};
    uiSleep 4;
    closeDialog 0;
    [player,"AUS"] call A38_fnc_sofSelect;
    private _until = diag_tickTime + 20;
    waitUntil {uiSleep 0.5; count units group player >= 10 || {diag_tickTime > _until}};
    player allowDamage false;
    { _x allowDamage false; } forEach units group player;
    private _uid = getPlayerUID player;
    if (_uid == "") then {_uid = "_SP_PLAYER_";};
    [_uid,5000] call A38_fnc_walletAdd;
    [] call A38_fnc_sofStoryTick;
    private _assert = {params ["_ok","_label",["_value",""]];diag_log format ["[A38][UIREVIEW] %1 %2 %3",["FAIL","PASS"] select _ok,_label,_value];};
    private _actions = actionIDs player apply {(player actionParams _x) select 0};
    [(_actions findIf {(_x find "Планшет ССО") >= 0}) >= 0,"TABLET_ACTION",_actions] call _assert;
    ["OPS"] call A38_fnc_terminal;
    private _d = findDisplay 38000;
    [!isNull _d,"OPEN_TABLET"] call _assert;
    [lbSize (_d displayCtrl 38002) >= 4,"MISSION_LIST",lbSize (_d displayCtrl 38002)] call _assert;
    private _id = (_d displayCtrl 38002) lbData 0;
    [1] call A38_fnc_terminalButton;
    uiSleep 2;
    private _op = A38_OPS select {(_x select 0) == _id};
    [count _op == 1 && {[_uid,"ACCEPTED"] in ((_op select 0) select 11)},"ACCEPT_OPERATION",_id] call _assert;
    ["BUY"] call A38_fnc_terminalTab;
    [lbSize (_d displayCtrl 38002) == count A38_SHOP_FACTIONS,"ALL_COALITION_FACTIONS",lbSize (_d displayCtrl 38002)] call _assert;
    private _catalog = call A38_fnc_buyCatalog;
    private _coverage = A38_SHOP_FACTIONS apply {
        private _origin = _x select 0;
        [_origin,{(_x select 7) == _origin && {(_x select 3) == "INF"}} count _catalog,
            {(_x select 7) == _origin && {(_x select 3) != "INF"}} count _catalog]
    };
    diag_log format ["[A38][UIREVIEW] CATALOG %1",_coverage];
    private _ids = _catalog apply {_x select 0};
    [count (_ids arrayIntersect _ids) == count _ids,"UNIQUE_CATALOG_IDS"] call _assert;
    private _missing = [];
    {
        private _fac = toLower getText (_x >> "faction");
        private _class = configName _x;
        if ((getNumber (_x >> "scope") == 2 || {getNumber (_x >> "scopeCurator") == 2}) && {getNumber (_x >> "side") == 1}
            && {_class isKindOf "CAManBase" || {_class isKindOf "LandVehicle"} || {_class isKindOf "Air"} || {_class isKindOf "StaticWeapon"}}
            && {!(_class in _ids)}) then {_missing pushBack _class;};
    } forEach ("true" configClasses (configFile >> "CfgVehicles"));
    [count _missing == 0,"COMPLETE_LOADED_CATALOG",_missing] call _assert;
    // Buy a declared NATO squad while the player has selected Australia.
    [1] call A38_fnc_terminalButton;
    [1] call A38_fnc_terminalButton;
    private _troopList = _d displayCtrl 38002;
    private _groupRow = -1;
    for "_i" from 0 to (lbSize _troopList - 1) do {if ((_troopList lbData _i) == "INF4:NATO") exitWith {_groupRow = _i;};};
    [_groupRow >= 0,"FACTION_INFANTRY_MENU"] call _assert;
    _troopList lbSetCurSel (_groupRow max 0);
    private _before = count units group player;
    private _funds = [_uid] call A38_fnc_walletGet;
    [1] call A38_fnc_terminalButton;
    uiSleep 2;
    [count units group player == _before + 4 && {([_uid] call A38_fnc_walletGet) == _funds - 200},"BUY_INFANTRY",[count units group player,[_uid] call A38_fnc_walletGet]] call _assert;
    private _wanted = ((_catalog select {(_x select 0) == "INF4:NATO"}) select 0) select 8;
    private _bought = (units group player) select {(_x getVariable ["A38_buyer",""]) == _uid};
    [(_bought apply {typeOf _x}) isEqualTo _wanted,"EXACT_FACTION_SQUAD",_bought apply {typeOf _x}] call _assert;
    // The exact class selector must also work for a single foreign-faction soldier.
    private _one = (_catalog select {(_x select 3) == "INF" && {(_x select 4) == 1} && {(_x select 7) == "NATO"}}) select 0;
    private _rosterBefore = units group player;
    [player,_one select 0] call A38_fnc_playerBuy;
    uiSleep 1;
    private _added = (units group player) - _rosterBefore;
    [count _added == 1 && {typeOf (_added select 0) == (_one select 6)},"EXACT_SINGLE_INFANTRY",_added apply {typeOf _x}] call _assert;
    uiNamespace setVariable ["A38_TERM_SEARCH","hunter"];
    (_d displayCtrl 38004) ctrlSetText "hunter";
    [] call A38_fnc_terminalFill;
    private _list = _d displayCtrl 38002;
    private _row = -1;
    for "_i" from 0 to (lbSize _list - 1) do {if ((_list lbData _i) == "B_MRAP_01_F") exitWith {_row = _i;};};
    [_row >= 0,"EXACT_CATALOG_SEARCH"] call _assert;
    if (_row >= 0) then {
        _list lbSetCurSel _row;
        _funds = [_uid] call A38_fnc_walletGet;
        [1] call A38_fnc_terminalButton;
        uiSleep 2;
        private _found = A38_PURCHASED select {typeOf _x == "B_MRAP_01_F" && {alive _x}};
        [count _found == 1 && {([_uid] call A38_fnc_walletGet) < _funds},"BUY_EXACT_VEHICLE",_found apply {getPosATL _x}] call _assert;
    };
    ["OPS"] call A38_fnc_terminalTab;
    hintSilent "";
    diag_log "[A38][UIREVIEW] READY_FOR_VISUAL";
};
