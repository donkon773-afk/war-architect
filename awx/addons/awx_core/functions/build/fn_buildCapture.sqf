/*
    AWX_fnc_buildCapture  (client, spawned by AWX_fnc_postInit)
    A3U gives the "Take the Flag" action only to rebels and civilians
    (fn_createZoneFlag.sqf, fn_flagaction.sqf). With Build.capture = 1 a player of the
    scenario side gets "Захватить флаг для своей стороны" on every zone flag within 60 m
    whose zone (airport, resource, factory, outpost, seaport, military base) the side does
    not own; the action runs AWX_fnc_buildCaptureDo.
*/
if (!hasInterface) exitWith {};
if (([["Build", "enabled"], 0] call AWX_fnc_cfg) != 1 || {([["Build", "capture"], 1] call AWX_fnc_cfg) != 1}) exitWith {};
private _name = toLowerANSI (["playerSide", "rebels"] call AWX_fnc_cfg);
if !(_name in ["occupants", "invaders"]) exitWith {};
waitUntil { sleep 1; !isNull player && {!isNil "initClientDone"} && {!isNil "AWX_serverReady"} };
if !([player] call AWX_fnc_isPlayerFactionUnit) exitWith {};

while { isNil "AWX_ended" } do {
    sleep 5;
    private _zones = [];
    { _zones append (missionNamespace getVariable [_x, []]) } forEach ["airportsX", "resourcesX", "factories", "outposts", "seaports", "milbases"];
    if (_zones isNotEqualTo []) then {
        {
            private _flag = _x;
            if !(_flag getVariable ["AWX_capAction", false]) then {
                private _marker = [_zones, getPosATL _flag] call BIS_fnc_nearestPosition;
                if ((_flag distance2D getMarkerPos _marker) < (100 max (selectMax getMarkerSize _marker))) then {
                    _flag setVariable ["AWX_capAction", true];
                    _flag setVariable ["AWX_capMarker", _marker];
                    _flag addAction [
                        "<img image='\A3\ui_f\data\igui\cfg\actions\takeflag_ca.paa' size='1.6' shadow=2 /> <t color='#9fd86b'>Захватить флаг для своей стороны</t>",
                        { _this spawn AWX_fnc_buildCaptureDo }, nil, 6, true, true, "",
                        "isNil 'AWX_capturing' && {[_this] call AWX_fnc_isPlayerFactionUnit} && {(sidesX getVariable [_target getVariable ['AWX_capMarker', ''], sideUnknown]) != (call AWX_fnc_playerSideValue)}",
                        4
                    ];
                };
            };
        } forEach (nearestObjects [player, ["FlagCarrier"], 60]);
    };
};
