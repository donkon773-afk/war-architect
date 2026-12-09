/*
    A38_fnc_sofActBeat — plays one radio beat of Act I (server, through spawn).

    Beats form one queue without overlap: A38_fnc_sofActTick starts the next beat only after the length of
    this one has passed. The list of listeners is taken again for every line, so a player who joins in the
    middle hears the rest. Only sends messages, the state of the war is not touched here.

    Params: 0 ARRAY lines [[channel, callsign, text, pause after the line, s], ...] (A38_fnc_sofActLines)
*/
if (!isServer || {isRemoteExecuted}) exitWith {};
params [["_lines", []]];
{
    _x params ["_channel", "_callsign", "_text", ["_pause", 4]];
    private _players = allPlayers select {
        alive _x && {isPlayer _x} && {!(_x isKindOf "HeadlessClient_F")} && {side group _x == west} && {_x getVariable ["A38_sofReady", false]}
    };
    if (count _players > 0) then { [_channel, _callsign, _text, _players] call A38_fnc_radioSay; };
    sleep _pause;
} forEach _lines;
