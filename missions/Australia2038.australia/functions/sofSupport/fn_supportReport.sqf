/*
    A38_fnc_supportReport — a player reports the enemy to headquarters (server entry point: tablet, radio, MACS).

    Checks the player and the 20 s pause and queues one row. The link, the snapshot of what is really
    there, the answer and the pay all belong to A38_fnc_supportTick: the link check is guarded against
    remote-exec calls and this function is one.

    Params: 0 OBJECT player, 1 STRING kind INF, ARM, AIR, AD, ARTY, LOG or "" (read from the text),
            2 ARRAY point or [], 3 STRING the player's words, 4 STRING via "TABLET" or "RADIO"
*/
params [["_unit", objNull, [objNull]], ["_kind", "", [""]], ["_point", [], [[]]], ["_text", "", [""]], ["_via", "TABLET", [""]]];
if (isMultiplayer && {isRemoteExecuted} && {remoteExecutedOwner != owner _unit}) exitWith {};
if (!isServer || {isNil "A38_SUPPORT_QUEUE"} || {isNull _unit} || {!alive _unit} || {!isPlayer _unit} || {side group _unit != west}) exitWith {};
if !(_kind in ["INF", "ARM", "AIR", "AD", "ARTY", "LOG", ""]) exitWith {};
if !(_via in ["TABLET", "RADIO"]) exitWith {};
private _uid = getPlayerUID _unit;
if (_uid == "" && {isMultiplayer}) exitWith {};
if (_uid == "") then { _uid = "_SP_PLAYER_"; };

private _stamp = "R:" + _uid;
if (diag_tickTime < (A38_SUPPORT_COOLDOWN getOrDefault [_stamp, 0])) exitWith {
    ["Перт: предыдущее донесение ещё разбираем, передайте чуть позже.", false] remoteExecCall ["A38_fnc_playerMessage", _unit];
};
A38_SUPPORT_COOLDOWN set [_stamp, diag_tickTime + 20];
A38_SUPPORT_QUEUE pushBack ["REPORT", _unit, _uid, _kind, +_point, toString ((toArray _text) select [0, 240]), _via];
