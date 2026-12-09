/* Representative physical APS interception; no global APS assignment. */
private _base=getArray(missionConfigFile >> "CfgNeroOperation" >> "spawnEast");
private _p=[_base getPos [2500,45],0,500,12,0,.35,0,[],[_base,_base]] call BIS_fnc_findSafePos;
private _tank=createVehicle ["B_MBT_01_cannon_F",_p,[],0,"NONE"];_tank setDir 0;
private _g=createGroup east;private _shooter=_g createUnit ["O_Soldier_F",_p getPos [150,0],[],0,"NONE"];
if (!isNil "chg_aps_fnc_init") then {
 [_tank] call chg_aps_fnc_init;sleep 3;
 private _before=(_tank getVariable ["chg_aps_charges_left",0])+(_tank getVariable ["chg_aps_charges_right",0]);
 private _target=(_tank modelToWorld [0,0,1.4]);private _start=_target getPos [25,0];_start set [2,_target#2];
 private _rocket=createVehicle ["R_PG32V_F",_start,[],0,"NONE"];
 _rocket setShotParents [_shooter,_shooter];private _dir=vectorNormalized (_target vectorDiff _start);_rocket setVectorDir _dir;_rocket setVelocity (_dir vectorMultiply 90);
 sleep 1;
 private _after=(_tank getVariable ["chg_aps_charges_left",0])+(_tank getVariable ["chg_aps_charges_right",0]);
 ["APS initialized with finite charges",_before==6] call WA_auditCheck;
 ["APS spends a charge on incoming rocket",_after<_before] call WA_auditCheck;
 diag_log format ["[WA MECHANICS APS] before=%1 after=%2 damage=%3 rocketNull=%4",_before,_after,damage _tank,isNull _rocket];
 if (!isNull _rocket) then {deleteVehicle _rocket;};
};
deleteVehicle _tank;deleteVehicle _shooter;deleteGroup _g;
private _era=createVehicle ["rhs_t72bd_tv",_p,[],0,"NONE"];
private _hits=getAllHitPointsDamage _era;
private _index=(_hits#0) findIf {toLower _x find "era"==0};
["RHS ERA hitpoints available in runtime",_index>=0] call WA_auditCheck;
if (_index>=0) then {
 _era setHitIndex [_index,1,false];
 private _now=getAllHitPointsDamage _era;
 private _repair=[.6,_now#0,_now#2] call NeroOP_fnc_campaignRepairPlan;
 ["field repair does not restore spent ERA",((_repair#1)#_index)==1] call WA_auditCheck;
 diag_log format ["[WA MECHANICS ERA] hitpoint=%1 spent=%2 repairValue=%3",(_now#0)#_index,(_now#2)#_index,(_repair#1)#_index];
};
deleteVehicle _era;
