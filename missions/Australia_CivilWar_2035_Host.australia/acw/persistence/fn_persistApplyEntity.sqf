/* Applies validated capture to an existing entity. Seat and final simulation are applied by hostLoad. */
params ["_object","_row",["_finalize",true]];
if (isNull _object || {count _row != 20}) exitWith {false};
_row params ["_class","_pos","_vectors","_damage","_fuel","_sim","_damageAllowed","_hidden","_lock","_loadout","_cargo","_magazines","_pylons","_textures","_animations","_vars","_identity","_velocity","_engine","_hitpoints"];
_object enableSimulationGlobal false;
_object allowDamage false;
_object setVectorDirAndUp _vectors;
_object setPosATL _pos;
if (_object isKindOf "CAManBase") then {
 _object setUnitLoadout [_loadout,false];
 _identity params ["_rank","_skill","_name","_face","_speaker","_pose"];
 _object setRank _rank;_object setSkill _skill;_object setName _name;_object setFace _face;_object setSpeaker _speaker;_object setUnitPos _pose;
} else {
 private _applyCargo = {
  params ["_box","_data"];
  _data params ["_weapons","_mags","_items","_bags","_children"];
  clearWeaponCargoGlobal _box;clearMagazineCargoGlobal _box;clearItemCargoGlobal _box;clearBackpackCargoGlobal _box;
  {_box addWeaponWithAttachmentsCargoGlobal [_x,1];} forEach _weapons;
  {_box addMagazineAmmoCargo [_x select 0,1,_x select 1];} forEach _mags;
  { _box addItemCargoGlobal [_x,(_items select 1) select _forEachIndex]; } forEach (_items select 0);
  { _box addBackpackCargoGlobal [_x,(_bags select 1) select _forEachIndex]; } forEach (_bags select 0);
  private _containers = everyContainer _box;
  {private _child=_x;private _at=_containers findIf {(_x select 0)==(_child select 0)};if (_at>=0) then {[_containers select _at select 1,_child select 1] call _applyCargo;_containers deleteAt _at;};} forEach _children;
 };
 [_object,_cargo] call _applyCargo;
 private _removed=[];
 {private _key=[_x select 0,_x select 1];if !(_key in _removed) then {_object removeMagazinesTurret _key;_removed pushBack _key;};} forEach magazinesAllTurrets _object;
 {_object addMagazineTurret [_x select 0,_x select 1,_x select 2];} forEach _magazines;
 { _object setPylonLoadout [_x select 0,_x select 3,true,_x select 2];_object setAmmoOnPylon [_x select 0,_x select 4]; } forEach _pylons;
 _object setFuel _fuel;_object lock _lock;
};
{_object setObjectTextureGlobal [_forEachIndex,_x];} forEach _textures;
{_object animateSource [_x select 0,_x select 1,true];} forEach _animations;
{_object setVariable [_x select 0,_x select 1,true];} forEach _vars;
if(!isNil{_object getVariable "ACW_persistRadarOn"})then{_object setVehicleRadar(if(_object getVariable "ACW_persistRadarOn")then{1}else{2});};
if (_object isKindOf "CAManBase") then {_object setCaptive (_object getVariable ["ACW_persistCaptive",false]);};
_object setVariable ["DCW_disable_cache",true];
// setDamage remains effective with allowDamage false; no reward script is called here.
_object setDamage _damage;
if (count _hitpoints==3) then {{_object setHitPointDamage [_x,(_hitpoints select 2) select _forEachIndex];} forEach (_hitpoints select 0);};
_object hideObjectGlobal _hidden;
if (_finalize) then {_object allowDamage _damageAllowed;_object enableSimulationGlobal _sim;_object engineOn _engine;_object setVelocity _velocity;};
true
