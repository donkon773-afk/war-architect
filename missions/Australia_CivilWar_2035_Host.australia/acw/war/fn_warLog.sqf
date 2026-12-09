params ["_text",["_notify",false]];
if(isNil "ACW_war")exitWith{};
private _events=ACW_war getOrDefault["events",[]];
_events pushBack[time,_text];
if(count _events>35)then{_events deleteAt 0;};
ACW_war set["events",_events];
diag_log format["[ACW][WAR] %1",_text];
if(_notify && {hasInterface})then{systemChat _text;};
