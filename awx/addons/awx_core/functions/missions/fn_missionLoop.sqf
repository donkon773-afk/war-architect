/*
    AWX_fnc_missionLoop  (server, scheduled; from AWX_fnc_missionInit)
    Every 5 s each active mission is checked with AWX_fnc_missionCheck:
    - capture: the zone belongs to the side (A3U sidesX);
    - recon: a living player of the side stays within the mission radius (seconds in a row;
      leaving resets the counter);
    - hunt: kills counted by AWX_fnc_missionKilled;
    - delivery: the cargo truck is alive and within the radius of the target;
    and the time limit. A finished mission is closed by AWX_fnc_missionFinish. Every 30 s the
    officer NPC is checked (AWX_fnc_missionNpc) and the cargo marker follows the truck.
*/
if (!isServer) exitWith {};
if (!isNil "AWX_missionLoopRunning") exitWith {};
AWX_missionLoopRunning = true;
private _tick = 0;
while { isNil "AWX_ended" } do {
    sleep 5;
    _tick = _tick + 1;
    if (_tick mod 6 == 0) then { call AWX_fnc_missionNpc };
    if (AWX_missionList isEqualTo []) then { continue };
    private _side = call AWX_fnc_playerSideValue;
    private _players = allPlayers select { alive _x && {[_x] call AWX_fnc_isPlayerFactionUnit} };
    {
        private _hm = _x;
        private _type = _hm get "type";
        private _pos = _hm get "pos";
        private _radius = _hm get "radius";
        private _marker = _hm get "marker";
        private _owner = if (_marker == "") then { sideUnknown } else { sidesX getVariable [_marker, sideUnknown] };
        if (_type == "recon") then {
            private _near = (_players findIf { (_x distance2D _pos) <= _radius }) >= 0;
            _hm set ["present", if (_near) then { (_hm get "present") + 5 } else { 0 }];
        };
        private _cargo = _hm get "cargo";
        private _cargoAlive = !isNull _cargo && {alive _cargo};
        private _cargoDist = if (_cargoAlive) then { _cargo distance2D _pos } else { 1e9 };
        if (_type == "delivery" && {_cargoAlive}) then { (format ["AWX_mcargo_%1", _hm get "id"]) setMarkerPos (getPosATL _cargo) };
        private _result = [
            _type, _owner == _side, _hm get "present", _hm get "need", _hm get "kills", _hm get "need",
            _cargoAlive, _cargoDist, _radius, serverTime > (_hm get "expires")
        ] call AWX_fnc_missionCheck;
        if (_result != "wait") then { [_hm, _result] call AWX_fnc_missionFinish };
    } forEach +AWX_missionList;
};
AWX_missionLoopRunning = nil;
