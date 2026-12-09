/* Shared dispatch: original building/arsenal and a single support authority. */
params [["_service","",[""]]];
if (!hasInterface || {!isServer} || {!alive player} || {lifeState player=="INCAPACITATED"} || {missionNamespace getVariable["ACW_persistenceBusy",false]}) exitWith {false};
if (!(missionNamespace getVariable["ACW_ready",false])) exitWith {hint "Кампания ещё готовится.";false};
if (_service in ["BUILD","GARRISON","ARSENAL"] && {player distance2D ACW_basePos>350}) exitWith {hint "Для этого подойдите к штабу на 350 м.";false};
closeDialog 0;
switch true do {
 case (_service=="SUPPORT" || {_service=="BACK_BASE"}): {ACW_gearMenu=false;ACW_tab="base";[]call ACW_fnc_baseRefresh;[]spawn{uiSleep 0.05;[]call ACW_fnc_openUI;};};
 case (_service=="BUILD"): {[]spawn DCW_fnc_buildingDialog;};
 case (_service=="GARRISON"): {[]spawn DCW_fnc_recruitDialog;};
 case (_service=="RESTORE"): {[player,"RESTORE"]spawn ACW_fnc_campaignAction;};
 case (_service=="ARSENAL"): {
  private _gearUnits=(units group player) select {alive _x && {vehicle _x==_x} && {_x distance2D player<100}};
  private _gearRows=_gearUnits apply {["GEAR_"+str(_gearUnits find _x),format["Снаряжение: %1",name _x],"Полный оригинальный арсенал DCW для выбранного бойца. Боец должен находиться рядом пешком."]};
  _gearRows pushBack["BACK_BASE","Вернуться к базам и поддержке",""];
  // Commit mode and rows together after onUnload; a war refresh must not replace the new roster.
  [_gearUnits,_gearRows]spawn{
   params["_units","_rows"];uiSleep 0.05;
   ACW_gearMenu=true;ACW_gearUnits=_units;ACW_baseServices=_rows;ACW_tab="base";[]call ACW_fnc_openUI;
  };
 };
 case (_service find "GEAR_"==0): {
  private _unit=(missionNamespace getVariable["ACW_gearUnits",[]]) param[parseNumber(_service select[5]),objNull];
  ACW_gearMenu=false;
  if (isNull _unit || {!alive _unit} || {_unit distance2D player>100} || {vehicle _unit!=_unit} || {player distance2D ACW_basePos>350}) exitWith {hint "Боец должен быть пешком у штаба рядом с вами.";};
  UNIT_SHOWCASE=_unit;[]spawn DCW_fnc_editLoadout;
 };
 case (_service find "SUP_"==0): {[_service select[4]]spawn ACW_fnc_supportRequest;};
 case (_service find "TRAVEL_"==0): {["TRAVEL",_service select[7]]spawn ACW_fnc_baseAction;};
 case (_service find "LOG_"==0 && {!(_service in["LOG_MAP","LOG_CANCEL"])}): {["LOG",_service select[4]]spawn ACW_fnc_baseAction;};
 default {[_service]spawn ACW_fnc_baseAction;};
};
true
