if(!hasInterface || {!isServer} || {missionNamespace getVariable["ACW_inputsInstalled",false]})exitWith{};
if(isNil "CBA_fnc_addKeybind")exitWith{diag_log "[ACW][INPUT] CBA keybinding unavailable; use the field HQ action.";};
["ACW_SouthernCross","fieldHQ",["Полевой штаб","Снабжение, задания, отряды, база и сохранение кампании"],{
 if(dialog || {!isNull findDisplay 312} || {!(missionNamespace getVariable["ACW_uiReady",false])})exitWith{false};
 []call ACW_fnc_openUI;
 !isNull findDisplay 8800
},{},[60,[false,true,false]],false]call CBA_fnc_addKeybind;
ACW_inputsInstalled=true;
diag_log "[ACW][INPUT] One configurable HQ keybind; native CuratorInterface controls Zeus.";
