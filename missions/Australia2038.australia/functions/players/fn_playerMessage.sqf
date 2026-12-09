/*
    A38_fnc_playerMessage — a short message in the player's chat, optionally as a hint too (client).
    Sent with remoteExec as a mission function: CfgRemoteExec allows functions, while the commands
    hint and systemChat are blocked there (Commands mode 0).
    Params: 0 STRING text, 1 BOOL also as a hint (default true)
*/
params ["_text", ["_hint", true]];
if (!hasInterface) exitWith {};
if (_hint) then { hint _text; };
systemChat _text;
