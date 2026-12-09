if (!hasInterface) exitWith {};
if (isRemoteExecuted && {remoteExecutedOwner != 2}) exitWith {};
params ["_speaker","_text",["_sound","LF_Click"],["_channel","ALLY"]];
if (!(_text isEqualType "") || {count _text > 500}) exitWith {};
if (isNil "LF_radioQueue") then {LF_radioQueue = [];};
LF_radioQueue pushBack [_speaker,_text,_sound,_channel];
if (count LF_radioQueue > 12) then {LF_radioQueue deleteAt 0;};
