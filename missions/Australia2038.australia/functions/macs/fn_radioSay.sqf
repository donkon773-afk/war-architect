/*
    A38_fnc_radioSay — a line for the players (server): over the MACS radio net to those who carry
    a radio (squelch, on screen, in the radio's "Эфир"), as a plain message to the others and to
    everyone when the mod or its radio feed is off. JLC_fnc_radioShow keeps 220 bytes of a line, about
    110 Russian letters, so a longer line goes over the net in parts (A38_fnc_radioChunks).
    Params: 0 STRING channel (HQ, COMMAND, NEWS, INTEL, SQUAD), 1 STRING call sign, 2 STRING text,
            3 ARRAY players, 4 BOOL the plain message also as a hint (default false)
*/
params ["_channel", "_callsign", "_text", "_players", ["_hint", false]];
private _feed = !isNil "JLC_fnc_radioHas" && {!isNil "A38_MACS_ON"} && {A38_MACS_ON} && {["radioFeed", false] call JLC_fnc_setting};
private _radio = if (_feed) then { _players select { [_x] call JLC_fnc_radioHas } } else { [] };
if (count _radio > 0) then {
    { [_channel, _callsign, _x, false] remoteExecCall ["JLC_fnc_radioShow", _radio]; } forEach ([_text, 220] call A38_fnc_radioChunks);
};
private _rest = _players - _radio;
if (count _rest > 0) then { [format ["%1: %2", _callsign, _text], _hint] remoteExec ["A38_fnc_playerMessage", _rest]; };
