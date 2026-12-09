if (!hasInterface) exitWith {};
params [["_unit", player, [objNull]]];
if (isNull _unit || {_unit != player} || {(_unit getVariable ["A38_radioActionsLocal", objNull]) isEqualTo _unit}) exitWith {};
_unit setVariable ["A38_radioActionsLocal", _unit];
_unit addAction ["<t color='#a4dfc0'>Рация</t>", {
    // The window of the mod opens only for a radio it knows: an analyzer or a tfar_ set gets the mission's own.
    if (!isNil "JLC_fnc_radioOpen" && {(["A38_MACS", 1] call BIS_fnc_getParamValue) == 1} && {[player] call JLC_fnc_radioHas}) then {
        // What the player looks at now stays with the server for reports and support (fn_sofRadioOpen does the same).
        private _view = getCameraViewDirection player;
        private _azimuth = (((_view select 0) atan2 (_view select 1)) + 360) mod 360;
        private _aim = screenToWorld [0.5, 0.5];
        [player, [_aim select 0, _aim select 1, 0], _azimuth, getConnectedUAV player] remoteExecCall ["A38_fnc_supportLook", 2];
        ["SQUAD"] call JLC_fnc_radioOpen;
    } else {
        uiNamespace setVariable ["JLC_radioLook", nil];
        [] call A38_fnc_sofRadioOpen;
    };
}, nil, 0.3, false, true, "", "alive _this && {([_this] call A38_fnc_sofRadioKit) find true >= 0}"];
_unit addAction ["Разговор с персонажем", {
    if (!isNil "JLC_fnc_radioOpen" && {(["A38_MACS", 1] call BIS_fnc_getParamValue) == 1}) then {
        ["NPC"] call JLC_fnc_radioOpen;
    } else {
        [player, "TALK", 0, "", [], cursorObject] remoteExecCall ["A38_fnc_sofRadioAction", 2];
    };
}, nil, 0.25, false, true, "", "alive _this"];
_unit addAction ["Перехватить выбранную частоту анализатора", {
    private _low = missionNamespace getVariable ["#EM_SelMin", 0];
    private _high = missionNamespace getVariable ["#EM_SelMax", _low];
    A38_SELECTED_FREQ = (_low + _high) / 2;
    [player, "LISTEN", A38_SELECTED_FREQ] remoteExecCall ["A38_fnc_sofRadioAction", 2];
}, nil, 0.35, false, true, "", "([_this] call A38_fnc_sofRadioKit) select 1"];

if (missionNamespace getVariable ["A38_RADIO_CLIENT_LOOP", false]) exitWith {};
A38_RADIO_CLIENT_LOOP = true;
[] spawn {
    private _configured = false;
    private _nextChat = diag_tickTime + 90 + random 100;
    private _recentChat = [];
    while {true} do {
        if (alive player && {([player] call A38_fnc_sofRadioKit) select 1}) then {
            if (!_configured) then {
                {
                    missionNamespace setVariable [_x select 0, _x select 1];
                } forEach [
                    ["#EM_FMin",78], ["#EM_FMax",89], ["#EM_SMin",-60], ["#EM_SMax",-10],
                    ["#EM_SelMin",85.2], ["#EM_SelMax",85.4], ["#EM_Progress",0], ["#EM_Transmit",false]
                ];
                _configured = true;
            };
            private _peaks = [];
            {
                _x params ["", "_frequency", "_range", "_pos"];
                private _strength = 1 - ((player distance2D _pos) / _range);
                if (_strength > 0) then {
                    private _angle = abs (((player getDir _pos) - (getDir player) + 540) mod 360 - 180);
                    private _quality = _strength * (0.4 + 0.6 * ((1 - _angle / 125) max 0));
                    _peaks append [_frequency, -60 + 47 * _quality];
                };
            } forEach (missionNamespace getVariable ["A38_RADIO_PUBLIC", []]);
            missionNamespace setVariable ["#EM_Values", _peaks];
        } else {
            if (_configured) then { missionNamespace setVariable ["#EM_Values", []]; _configured = false; };
        };
        if (diag_tickTime >= _nextChat) then {
            _nextChat = diag_tickTime + 110 + random 140;
            private _squad = units group player select {alive _x && {!isPlayer _x} && {!(_x getVariable ["A38_sofEvac", false])} && {_x distance player < 18} && {behaviour _x != "COMBAT"}};
            if (alive player && {behaviour player != "COMBAT"} && {((player getVariable ["A38_worldStatus", [0]]) select 0) < 40}
                && {count _squad > 1} && {isNull findDisplay 38100} && {!dialog}) then {
                private _first = selectRandom _squad;
                private _second = selectRandom (_squad - [_first]);
                private _act = missionNamespace getVariable ["A38_ACT_PUBLIC", []];
                private _pairs = [_act param [0, 1], _act param [6, ""]] call A38_fnc_sofActChatter;
                // The list changes with the stage, so what was said is remembered by the words.
                private _available = _pairs select {!((_x select 0) in _recentChat)};
                if (_available isEqualTo []) then {_available = _pairs; _recentChat = [];};
                (selectRandom _available) params ["_one", "_two"];
                _recentChat pushBack _one;
                if (count _recentChat > 3) then {_recentChat deleteAt 0;};
                systemChat format ["%1: %2", name _first, _one];
                [_second, _two] spawn { params ["_soldier", "_line"]; uiSleep 2; if (alive _soldier && {_soldier distance player < 18} && {behaviour _soldier != "COMBAT"}) then { systemChat format ["%1: %2", name _soldier, _line]; }; };
            };
        };
        uiSleep ([2, 0.65] select _configured);
    };
};
