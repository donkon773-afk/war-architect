/*
    A38_fnc_supportFire — one artillery or rocket salvo, spawned by A38_fnc_supportTick (server).
    Only shells and radio lines: it never touches the state of the war. The effect on formations
    comes back as a queue row of the tick.

    ARTY  6 Sh_155mm_AMOS, spread 60 m, every 4 s
    MLRS  12 R_230mm_fly, spread 110 m, every 1.2 s. Not R_230mm_HE: that one is a submunition.

    Params: 0 STRING key, 1 ARRAY position, 2 NUMBER flight time in real seconds, 3 ARRAY players to tell
*/
if (!isServer || {isRemoteExecuted}) exitWith {};
params ["_key", "_pos", "_flight", "_players"];
if (!canSuspend) exitWith {};

private _arty = _key == "ARTY";
private _ammo = ["R_230mm_fly", "Sh_155mm_AMOS"] select _arty;
private _rounds = [12, 6] select _arty;
private _spread = [110, 60] select _arty;
private _gap = [1.2, 4] select _arty;
private _say = {
    params ["_event"];
    ["HQ", "Перт", [_event, _key, floor random 6] call A38_fnc_supportLine, _players select { !isNull _x }] call A38_fnc_radioSay;
};

["SHOT"] call _say;
sleep ((_flight - 5) max 1);
["SPLASH"] call _say;
sleep 5;
for "_i" from 1 to _rounds do {
    private _p = _pos getPos [_spread * sqrt (random 1), random 360];
    private _s = createVehicle [_ammo, [_p select 0, _p select 1, 250], [], 0, "CAN_COLLIDE"];
    _s setVectorUp [0, 0, -1];
    _s setVelocity [0, 0, -150];
    sleep _gap;
};
["DONE"] call _say;
