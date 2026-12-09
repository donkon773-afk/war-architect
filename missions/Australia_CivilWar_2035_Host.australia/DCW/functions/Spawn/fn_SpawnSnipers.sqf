/*
  Author: 
    Bidass

  Version:
    0.9.3

  Description:
    Spawn a sniper team around the designated position and radius

  Parameters:
    0: ARRAY - position
    1: NUMBER - radius
    2: NUMBER - Nb snipers (min 1)

  Returns:
    ARRAY - units array 
*/

private _pos = _this select 0;
private _radius = _this select 1;
private _nbSnipers = _this select 2;
private _units = [];

if (_nbSnipers > 0) then {
    _sniperPos = [_pos,1.1*_radius, 1.4*_radius, 2, 0, 20, 0] call BIS_fnc_findSafePos;
    _grp = createGroup SIDE_ENEMY;
    for "_xc" from 1 to _nbSnipers do {
        
        _unitName = ENEMY_SNIPER_UNITS call BIS_fnc_selectRandom;
        _unit = _grp createUnit [_unitName, _sniperPos,[],AI_SKILLS,"NONE"];
        [_unit] joinSilent _grp;

        [_unit,"ColorRed"] call DCW_fnc_addmarker;
        _unit setVariable["DCW_Type","sniper", true];
        UNITS_SPAWNED_CLOSE pushback _unit;
        _unit doWatch _pos;

        // Spawn the sniper
        if (_xc == 1)then{
          _unit call DCW_fnc_loadoutSniper;
          _unit setVariable["DCW_TaskNotCompleted",true, true];
          _unit setUnitPos "DOWN";
          
           //Handle success of the mission
        }else{
          // Spawn the spotter
          _unit call DCW_fnc_loadoutSpotter;
          _unit setUnitPos "MIDDLE";
          _unit addWeapon "Binocular";
          _unit selectWeapon "Binocular";
        };

        _unit setVariable["DCW_sniperGroup",_grp];
        _unit addEventHandler["Killed",{
         params["_unit"];private _g=_unit getVariable["DCW_sniperGroup",grpNull];
         if(isServer && {!isNull _g} && {{alive _x}count units _g==0})then{
          private _root=_g getVariable["DCW_sniperTask",objNull];if(!isNull _root)then{_root call DCW_fnc_success;};
         };
        }];
        if(_xc==1)then{_grp setVariable["DCW_sniperTask",_unit];};
        _units pushBack _unit;
    };
};


_units;