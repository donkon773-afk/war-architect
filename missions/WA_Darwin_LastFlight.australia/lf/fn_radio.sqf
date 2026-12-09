params ["_key",["_text",""],["_speaker","Перехват штаба ВМС НОАК"]];
if (!isServer) exitWith {};
private _line = LF_dialogues getOrDefault [_key,[]];
if (_line isEqualTo []) then {_line = [_speaker,_text,"LF_Click",if ((_speaker find "ВМС НОАК") >= 0) then {"ENEMY"} else {"ALLY"}];};
_line remoteExecCall ["LF_fnc_receiveRadio",0];
diag_log format ["[LF RADIO] %1: %2",_key,_line # 1];
