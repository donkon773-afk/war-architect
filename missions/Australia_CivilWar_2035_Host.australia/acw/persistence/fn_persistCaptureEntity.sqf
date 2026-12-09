/* Serializable entity v1: class,pos,[dir,up],damage,fuel,simulation,damageAllowed,
   hidden,lock,loadout,cargo,magazines,pylons,textures,animations,vars,identity,
   velocity,engine,hitpoints. Never stores object/group/code/config references. */
params ["_object"];
if (isNull _object) exitWith {[]};
private _cargo = {
 params ["_box",["_depth",0]];
 [weaponsItemsCargo _box,magazinesAmmoCargo _box,getItemCargo _box,getBackpackCargo _box,
  if (_depth < 5) then {(everyContainer _box) apply {[_x select 0,[_x select 1,_depth+1] call _cargo]}} else {[]}]
};
private _man = _object isKindOf "CAManBase";
private _vars = [];
{if (!isNil {_object getVariable _x}) then {_vars pushBack [_x,_object getVariable _x];};} forEach ["ACW_owned","ACW_purchased","DCW_price","ACW_cargoDelivered","ACW_defence","ACW_persistZeus","DCW_unit_injured"];
if (_man) then {_vars pushBack ["ACW_persistCaptive",captive _object];};
if(!_man && {([typeOf _object]call ACW_fnc_defenceProfile)select 0 in["sam","radar"]})then{_vars pushBack["ACW_persistRadarOn",isVehicleRadarOn _object];};
if(!isNil{_object getVariable "ACW_siteReadiness"})then{_vars pushBack["ACW_siteReadiness",_object getVariable "ACW_siteReadiness"];};
private _pylons=(getAllPylonsInfo _object) apply {_x select [0,5]};
private _pylonMags=_pylons apply {_x select 3};
private _animations = (configProperties [configFile >> "CfgVehicles" >> typeOf _object >> "AnimationSources","isClass _x",true]) apply {private _name=configName _x;[_name,_object animationSourcePhase _name]};
[typeOf _object,getPosATL _object,[vectorDir _object,vectorUp _object],damage _object,
 fuel _object,simulationEnabled _object,isDamageAllowed _object,isObjectHidden _object,
 locked _object,if (_man) then {getUnitLoadout _object} else {[]},if (_man) then {[]} else {[_object] call _cargo},
 if (_man) then {[]} else {((magazinesAllTurrets _object) select {!((_x select 0) in _pylonMags)}) apply {_x select [0,3]}},
 _pylons,getObjectTextures _object,_animations,_vars,
 if (_man) then {[rank _object,skill _object,name _object,face _object,speaker _object,unitPos _object]} else {[]},
 velocity _object,isEngineOn _object,getAllHitPointsDamage _object]
