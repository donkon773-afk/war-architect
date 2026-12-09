/* Runs on every owner, including HC/JIP. No remote script execution or hidden launch. */
if (missionNamespace getVariable ["NeroMS_started",false]) exitWith {};
NeroMS_started=true;
diag_log format ["[NeroMS] service started owner=%1",clientOwner];
[] spawn {
 while {true} do {
  {if (local _x && {!(_x getVariable ["NeroMS_firedEH",false])}) then {
   _x setVariable ["NeroMS_firedEH",true];
   _x addEventHandler ["Fired",{_this call NeroMS_fnc_fired;}];
  };
  if (local _x) then {
   if (typeOf _x in ["WA_M142_ATACMS_M39","WA_M142_ATACMS_M39A1"]) then {_x call NeroMS_fnc_atacmsLoadout;};
   if (_x isKindOf "WA_MiG31K_OPFOR" && {!isNil "WA31_fnc_initLoadout"}) then {_x call WA31_fnc_initLoadout;};
  };} forEach vehicles;
  sleep 1;
 };
};
