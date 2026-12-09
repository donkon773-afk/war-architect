/*
    A38_fnc_roadMarch — ground vehicles with an AI driver keep to the roads outside a fight.

    The rule lives on the vehicle, so it does not matter how the order came: a waypoint, doMove, the map,
    the radio, MACS. It runs every ~5 s where AI vehicles are local and never waits: on the server
    (A38_fnc_serverLoop), on a client for the vehicles of its player's group (A38_fnc_clientLoop, only when
    that client is not the server, so singleplayer has one loop), on the headless client (initPlayerLocal.sqf).

    The road is forced only while the vehicle has a long way to go and nothing needs it off the road:
      no destination                                         off
      contact: driver in COMBAT or a known enemy within 800 m  off, until 60 s after the last contact
      destination within 300 m                               off, the last stretch may lie off the road
      moved under 15 m in 40 s, destination further away     off for 90 s, so it can leave the road
      otherwise                                              on, when a road is within 500 m
    A follower of a column goes where its leader goes. Commands go out only on a change.
    Tied while AWARE, a crew of an AI-led group goes SAFE: in AWARE a tracked vehicle was seen to keep 50 m beside the
    road even with forceFollowRoad on. The group of a player keeps the stance he gave it.

    Scripted elements that steer their own vehicles set A38_noRoad (public) and stay out of all this.

    Vehicle variables, local to this machine: A38_roadOn, A38_roadContactAt, A38_roadFreeUntil, A38_roadMark [pos, time]
*/
if (isRemoteExecuted) exitWith {};
private _now = diag_tickTime;

private _wanted = {
    params ["_veh", "_driver"];
    private _goal = expectedDestination _driver;
    if ((_goal select 1) == "FormationPlanned" && {(leader group _driver) != _driver}) then {
        _goal = expectedDestination (leader group _driver);
    };
    if (((_goal select 1) find "DoNotPlan") == 0) exitWith {
        _veh setVariable ["A38_roadMark", []];
        false
    };
    private _enemy = _driver findNearestEnemy _driver;
    if ((behaviour _driver) == "COMBAT" || {!isNull _enemy && {(_driver distance _enemy) < 800}}) then {
        _veh setVariable ["A38_roadContactAt", _now];
    };
    if (_now - (_veh getVariable ["A38_roadContactAt", -1e6]) < 60 || {(_veh distance2D (_goal select 0)) < 300}) exitWith {
        _veh setVariable ["A38_roadMark", []];
        false
    };
    if (_now < (_veh getVariable ["A38_roadFreeUntil", 0])) exitWith { false };
    private _mark = _veh getVariable ["A38_roadMark", []];
    if (count _mark != 2 || {(_veh distance2D (_mark select 0)) >= 15}) exitWith {
        _veh setVariable ["A38_roadMark", [getPosATL _veh, _now]];
        true
    };
    if (_now - (_mark select 1) < 40) exitWith { true };
    _veh setVariable ["A38_roadFreeUntil", _now + 90];
    _veh setVariable ["A38_roadMark", []];
    false
};

{
    private _veh = _x;
    private _driver = driver _veh;
    if (local _veh && {_veh isKindOf "LandVehicle"} && {!(_veh isKindOf "StaticWeapon")} && {alive _veh} && {canMove _veh}
        && {alive _driver} && {!isPlayer _driver} && {!(_veh getVariable ["A38_noRoad", false])}) then {
        private _want = [_veh, _driver] call _wanted;
        private _on = _veh getVariable ["A38_roadOn", false];
        if (_want && {!_on} && {count (_veh nearRoads 500) > 0}) then {
            _veh forceFollowRoad true;
            _veh setVariable ["A38_roadOn", true];
            private _cars = [];
            { if (!isNull objectParent _x) then { _cars pushBackUnique (objectParent _x); }; } forEach units group _driver;
            if (count _cars > 1) then { _veh setConvoySeparation 30; };
            if ((behaviour _driver) == "AWARE" && {!isPlayer (leader group _driver)}) then { (group _driver) setBehaviour "SAFE"; };
        };
        if (!_want && {_on}) then {
            _veh forceFollowRoad false;
            _veh setVariable ["A38_roadOn", false];
        };
    };
} forEach vehicles;
