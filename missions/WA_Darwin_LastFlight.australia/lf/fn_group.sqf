params ["_id","_side","_center","_count",["_classes",[]],["_locked",false]];
if (_classes isEqualTo []) then {_classes = if (_side isEqualTo independent) then {LF_enemyClasses} else {LF_marineClasses};};
private _group = createGroup [_side,true];
_group setGroupIdGlobal [if (_side isEqualTo independent) then {"ВМС НОАК — " + _id} else {"USMC — " + _id}];
for "_i" from 0 to (_count-1) do {
 private _class = _classes # (_i mod count _classes);
 private _p = [_center,35,1] call LF_fnc_safePos;
 private _unit = _group createUnit [_class,_p,[],0,"NONE"];
 _unit setSkill 0.48;
 _unit setSkill ["aimingAccuracy",0.18];
 _unit setSkill ["spotDistance",0.55];
 _unit setVariable ["LF_enemy",_side isEqualTo independent];
 if (_locked) then {_unit disableAI "PATH";};
};
_group setBehaviourStrong "AWARE";
_group setCombatMode "YELLOW";
_group setFormation "STAG COLUMN";
_group setVariable ["LF_id",_id];
_group setVariable ["LF_locked",_locked];
if (_side isEqualTo independent) then {LF_enemyGroups set [_id,_group];};
_group
