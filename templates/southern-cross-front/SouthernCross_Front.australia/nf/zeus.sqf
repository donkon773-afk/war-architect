// Каталог куратора берётся из конфигурации загруженного пресета.
if (missionNamespace getVariable ["NF_zeusInitialized", false]) exitWith {};
NF_zeusInitialized = true;
NF_zeusPatches = ("true" configClasses (configFile >> "CfgPatches")) apply {configName _x};
activateAddons NF_zeusPatches;

NF_fnc_zeusUnlockAddons = {
    params ["_logic"];
    if (!isServer || {isNull _logic}) exitWith {};
    private _set = curatorAddons _logic;
    if (_set isNotEqualTo (_logic getVariable ["NF_zeusCatalog",["__initial__"]])) then {
        _logic addCuratorAddons NF_zeusPatches;
        _logic setVariable ["NF_zeusCatalog",curatorAddons _logic];
    };
};

NF_fnc_zeusConfigure = {
    params ["_logic"];
    if (!isServer || {isNull _logic}) exitWith {};
    [_logic] call NF_fnc_zeusUnlockAddons;
    {
        [_logic, _x, ["%ALL"]] call BIS_fnc_setCuratorAttributes;
    } forEach ["object", "player", "group", "waypoint", "marker"];
    if (_logic getVariable ["NF_zeusPropsStarted",false]) exitWith {};
    _logic setVariable ["NF_zeusPropsStarted",true];
    [_logic] spawn {
        params ["_logic"];
        waitUntil { sleep 0.05; NF_zeusPropsReady || {isNull _logic} };
        // Снимок реестра на момент создания куратора. Новые объекты придут очередью.
        private _props = +NF_zeusProps;
        for "_i" from 0 to (count _props - 1) step 16 do {
            if (isNull _logic) exitWith {};
            private _batch = (_props select [_i,16]) select {!isNull _x && {!(_x isKindOf "ThingEffect")}};
            if (_batch isNotEqualTo []) then { _logic addCuratorEditableObjects [_batch,false] };
            sleep 0.01;
        };
    };
};

if (isServer) then {
    NF_zeusProps = [];
    NF_zeusPropsReady = false;
    NF_zeusQueue = [];
    // Начальный снимок один на сервер, в дальнейшем реестр пополняет EntityCreated.
    [] spawn {
        private _initial = allMissionObjects "Thing";
        sleep 0.01;
        _initial append (allMissionObjects "Building");
        _initial = _initial select {!isNull _x && {!(_x isKindOf "ThingEffect")}};
        isNil {
            NF_zeusProps append _initial;
            NF_zeusProps = NF_zeusProps arrayIntersect NF_zeusProps;
            NF_zeusPropsReady = true;
        };
    };
    addMissionEventHandler ["EntityCreated", {
        params ["_obj"];
        if ((_obj isKindOf "Thing" || {_obj isKindOf "Building"}) && {!(_obj isKindOf "ThingEffect")}) then {
            NF_zeusProps pushBack _obj;
            if (!isNil "NF_zeusMods" && {count NF_zeusMods > 0}) then { NF_zeusQueue pushBack _obj };
        };
    }];
    [] spawn {
        private _compactAt = time + 120;
        while {(missionNamespace getVariable ["NF_winner",""]) == ""} do {
            sleep 5;
            if (time >= _compactAt && {NF_zeusPropsReady}) then {
                _compactAt = time + 120;
                private _old = NF_zeusProps;
                private _n = count _old;
                private _live = (_old select [0,_n]) select {!isNull _x};
                isNil {
                    _live append (_old select [_n]);
                    NF_zeusProps = _live;
                };
            };
            private _pending = [];
            isNil { _pending = NF_zeusQueue; NF_zeusQueue = [] };
            for "_i" from 0 to (count _pending - 1) step 16 do {
                private _batch = (_pending select [_i,16]) select {!isNull _x};
                if (_batch isNotEqualTo []) then {
                    { if (!isNull _x) then { _x addCuratorEditableObjects [_batch,false]; sleep 0.01 } } forEach (values NF_zeusMods);
                };
            };
        };
    };
    if (!isNil "NF_zeusMods") then {
        { [_y] call NF_fnc_zeusConfigure } forEach NF_zeusMods;
    };
};

if (!hasInterface) exitWith {};
call compile preprocessFileLineNumbers "nf\zeusGroups.sqf";

NF_fnc_zeusOpenAttributes = {
    params ["_display", "_entity"];
    if (isNull _display || {_display != findDisplay 312} || {isNull _entity}) exitWith {false};
    if (!isNull (uiNamespace getVariable ["zen_common_display",displayNull])) exitWith {false};
    if (diag_tickTime < (_display getVariable ["NF_zeusNextOpen",0])) exitWith {false};
    _display setVariable ["NF_zeusNextOpen",diag_tickTime + 0.35];
    // Эта сборка ZEN читает _checkEntity из области вызова при привязке окна к объекту.
    private _checkEntity = true;
    _entity call BIS_fnc_showCuratorAttributes
};

NF_fnc_zeusClickDown = {
    params ["_display", "_button", "_xPos", "_yPos", "_shift", "_ctrl", "_alt"];
    _display setVariable ["NF_zeusClickGesture", []];
    if (_button != 0 || {_shift || _ctrl || _alt}) exitWith {false};
    private _hit = curatorMouseOver;
    private _target = if ((_hit param [0, ""]) == "OBJECT") then {_hit select 1} else {objNull};
    _display setVariable ["NF_zeusClickGesture", [_target, getMousePosition, diag_tickTime,curatorSelected select 0]];
    false
};

NF_fnc_zeusDragged = {
    params ["_start","_end"];
    abs ((_end select 0) - (_start select 0)) > 6 * pixelW ||
    {abs ((_end select 1) - (_start select 1)) > 6 * pixelH}
};

NF_fnc_zeusClickUp = {
    params ["_display", "_button", "_xPos", "_yPos", "_shift", "_ctrl", "_alt"];
    private _click = _display getVariable ["NF_zeusClickGesture", []];
    _display setVariable ["NF_zeusClickGesture", []];
    if (_click isEqualTo [] || {_button != 0 || _shift || _ctrl || _alt}) exitWith {false};
    _click params ["_entity", "_start", "_time","_previous"];
    private _end = getMousePosition;
    if (diag_tickTime - _time > 0.45 || {[_start,_end] call NF_fnc_zeusDragged}) exitWith {false};
    [_display, _entity, _previous] spawn {
        disableSerialization;
        params ["_display", "_entity", "_previous"];
        uiSleep 0.01;
        private _selected = curatorSelected select 0;
        if (count _selected == 1 && {(_selected select 0) isEqualTo _entity || {_selected isNotEqualTo _previous}}) then {
            [_display, _selected select 0] call NF_fnc_zeusOpenAttributes;
        };
    };
    false
};

NF_fnc_zeusBind = {
    params ["_display","_logic"];
    if (isNull _display || {isNull _logic}) exitWith {};
    if !(_logic getVariable ["NF_zeusAttributesInstalled",false]) then {
        // Некоторые динамические модули не получают штатный обработчик двойного щелчка.
        if (((_logic getEventHandlerInfo ["CuratorObjectDoubleClicked",0]) param [2,0]) == 0) then {
            _logic addEventHandler ["CuratorObjectDoubleClicked", {
                [findDisplay 312, _this select 1] call NF_fnc_zeusOpenAttributes;
            }];
        };
        _logic setVariable ["NF_zeusAttributesInstalled",true];
    };
    if (_display getVariable ["NF_zeusGestureInstalled",false]) exitWith {};
    [_display] spawn NF_fnc_zeusGroupTrees;
    _display displayAddEventHandler ["MouseButtonDown",{_this call NF_fnc_zeusClickDown}];
    _display displayAddEventHandler ["MouseMoving",{
        params ["_display"];
        private _click = _display getVariable ["NF_zeusClickGesture",[]];
        if (_click isNotEqualTo [] && {[_click select 1,getMousePosition] call NF_fnc_zeusDragged}) then {
            _display setVariable ["NF_zeusClickGesture",[]];
        };
        false
    }];
    _display displayAddEventHandler ["MouseButtonUp",{_this call NF_fnc_zeusClickUp}];
    _display setVariable ["NF_zeusGestureInstalled",true];
};

[] spawn {
    disableSerialization;
    waitUntil {uiSleep 0.25; time > 0 && {!isNull player}};
    [objNull] call NF_fnc_zeusUnlockAddons;
    while {true} do {
        private _tick = diag_tickTime;
        private _gap = 0;
        waitUntil { uiSleep 0.1; _gap = diag_tickTime - _tick; _tick = diag_tickTime; !isNull findDisplay 312 && {!isNull getAssignedCuratorLogic player} };
        private _display = findDisplay 312;
        ["ZEUS", format ["открытие: пауза %1 с", _gap toFixed 1]] call NF_fnc_log;
        private _logic = getAssignedCuratorLogic player;
        [_display, _logic] call NF_fnc_zeusBind;
        waitUntil { uiSleep 0.2; isNull _display || {getAssignedCuratorLogic player != _logic} };
    };
};
