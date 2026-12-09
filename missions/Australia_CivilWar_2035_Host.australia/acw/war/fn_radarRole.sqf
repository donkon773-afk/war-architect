/* Radar personality by type. Returns [role, range m, revisit s, confirm large s, confirm small s,
   small-target range factor, sees low flyers, sector deg (0 = from config or 360)].
     ew   - early warning: very long range against large aircraft, slow, poor against small or low targets;
            warns of bombers and cruise-missile raids and lets batteries engage earlier
     acq  - acquisition / battle management: long range, medium tempo
     fc   - fire control: narrow sector, fast and precise confirmation
     low  - low-altitude gap filler: shorter range, but sees targets hugging the ground and small ones
     ship - shipborne air search
     std  - anything else that carries an air-search radar (range from the addon patch or the defence class)
   Game balance, keyed on the designation in the class or display name.                                  */
params ["_class"];
if (isNil "ACW_radarRoleCache") then {ACW_radarRoleCache = createHashMap;};
private _hit = ACW_radarRoleCache get _class;
if (!isNil "_hit") exitWith {_hit};
private _cfg = configFile >> "CfgVehicles" >> _class;
private _name = ((toLower (_class + " " + getText (_cfg >> "displayName"))) splitString " -_/()") joinString "";
private _has = {params ["_tokens"];(_tokens findIf {(_name find _x) >= 0}) >= 0};
private _profile = [_class] call ACW_fnc_defenceProfile;
private _patched = getNumber (_cfg >> "ACW_detectionRange");
private _result = ["",0,4,2,6,0.55,false,0];
if (_class isKindOf "Ship") then {
 _result = ["ship",25000,4,2,5,0.6,true,0];
} else {
 if ((_profile select 0) == "radar" || {_patched > 0}) then {
  _result = ["std",if (_patched > 0) then {_patched} else {(_profile select 2) max 16000},4,2,6,0.55,false,0];
  if ((_profile select 0) == "radar") then {
   if ([["76n6","clamshell","p15","p19","flatface","squateye","giraffe","sentinel","mpq64","kasta","lowalt"]] call _has) exitWith {_result = ["low",30000,3,2,4,0.8,true,0];};
   if ([["p12","p14","p18","p37","1s12","longtrack","spoonrest","tallking","64n6","91n6","bigbird","tps59","tpy2","36d6","tinshield","ewradar","earlywarning"]] call _has) exitWith {_result = ["ew",70000,8,2,12,0.4,false,0];};
   if ([["mpq53","mpq65","anmpq","30n6","92n6","flaplid","tombstone","gravestone","snr75","fansong","snr125","lowblow","1s32","pathand","1s91","straightflush","9s35","firedome","mpq46","firecontrol"]] call _has) exitWith {_result = ["fc",40000,2,1,3,0.6,false,120];};
   if ([["96l6","9s18","tubearm","snowdrift","p40","mpq50","acquisition","surveillance"]] call _has) exitWith {_result = ["acq",45000,4,2,6,0.55,false,0];};
  };
 };
};
ACW_radarRoleCache set [_class,_result];
_result
