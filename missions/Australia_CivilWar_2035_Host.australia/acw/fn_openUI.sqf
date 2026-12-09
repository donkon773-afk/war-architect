if (!hasInterface || {!alive player}) exitWith {};
if(lifeState player=="INCAPACITATED" || {player getVariable["dcw_surrender_action",false]})exitWith{};
if (!(missionNamespace getVariable ["ACW_uiReady",false])) exitWith {hint "Завершите выбор фракций и экипировки в стартовом меню.";};
if (dialog || {!isNull findDisplay 312}) exitWith {};
if(!isNil "ACW_mapOrderEH")then{removeMissionEventHandler["MapSingleClick",ACW_mapOrderEH];ACW_mapOrderEH=nil;ACW_mapGroup=grpNull;};
if(visibleMap)then{openMap false;};
if(!isNil "ACW_war")then{[]call ACW_fnc_baseRefresh;};
createDialog "ACW_Command";
