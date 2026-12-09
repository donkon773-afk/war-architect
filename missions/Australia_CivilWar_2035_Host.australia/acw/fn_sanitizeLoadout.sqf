/* Validate a config-derived loadout before setUnitLoadout sees private/missing
   weapon definitions. Never instantiate a preview unit and run its addon Init. */
params [["_loadout",[],[[]]]];
if(count _loadout!=10)exitWith{[]};
private _out=+_loadout;
private _valid={params["_root","_class"];private _cfg=configFile>>_root>>_class;_class=="" || {isClass _cfg && {isNumber(_cfg>>"scope")} && {getNumber(_cfg>>"scope")>0}}};
for "_i" from 0 to 2 do {
 private _weapon=+(_out select _i);
 if(count _weapon>0)then{
  if(!(["CfgWeapons",_weapon select 0]call _valid))then{_out set[_i,[]];}else{
   {if(_x<count _weapon && {(_weapon select _x)isEqualType ""} && {!( ["CfgWeapons",_weapon select _x]call _valid)})then{_weapon set[_x,""];};}forEach[1,2,3,6];
   _out set[_i,_weapon];
  };
 };
};
_out
