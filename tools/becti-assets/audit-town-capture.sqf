/* Isolated engine acceptance fixture: the production town_capture FSM must
   transfer ownership, then the native town income function must follow it. */
if (!isServer) exitWith {};
WA_QA_townCaptureDone=false;
[] spawn {
 private _readyUntil=diag_tickTime+180;
 waitUntil {sleep 0.5;missionNamespace getVariable ["CTI_Init_Server",false] && {count (missionNamespace getVariable ["CTI_Towns",[]])>0} || {diag_tickTime>_readyUntil}};
 private _towns=missionNamespace getVariable ["CTI_Towns",[]];
 if (count _towns==0) exitWith {
  ["native town capture fixture has initialized CTI towns",false,"CTI_Towns empty after server init"] call WA_QA_check;
  WA_QA_townCaptureDone=true;
 };

 private _base=getPosATL (west call CTI_CO_FNC_GetSideHQ);
 private _pos=[_base,1000,1500,8,0,0.35,0,[],_base] call BIS_fnc_findSafePos;
 if (count _pos<2 || {surfaceIsWater _pos}) then {_pos=_base getPos [1200,0];};
 private _logicGroup=createGroup sideLogic;
 private _town=_logicGroup createUnit ["Logic",_pos,[],0,"NONE"];
 private _flag=createVehicle ["Flagpole_F",_pos,[],0,"CAN_COLLIDE"];
 private _eastID=east call CTI_CO_FNC_GetSideID;
 private _westID=west call CTI_CO_FNC_GetSideID;
 private _townValue=200;
 _town setVariable ["cti_town_name","WA capture and income acceptance",true];
 _town setVariable ["cti_town_sideID",_eastID,true];
 _town setVariable ["cti_town_lastSideID",_eastID,true];
 _town setVariable ["cti_town_value",_townValue,true];
 _town setVariable ["cti_town_capture",CTI_TOWNS_CAPTURE_VALUE_CEIL,true];
 _town setVariable ["cti_town_flag",_flag,true];
 _town setVariable ["cti_town_occupation_active",false,true];
 _town setVariable ["cti_town_resistance_active",false,true];
 _town setVariable ["cti_town_resistance_groups",[],true];
 _town setVariable ["cti_town_occupation_groups",[],true];
 _town setVariable ["CTI_TOWN_GROUPS",[],true];
 _town setVariable ["CTI_ACTIVE",[],true];
 _town setVariable ["CTI_AVAILLABLE",[],true];
 _town setVariable ["cti_town_flag",_flag,true];
 _flag setFlagTexture (east call CTI_CO_FNC_GetSideFlag);

 private _captureGroup=createGroup [west,true];
 for "_i" from 1 to 4 do {
  private _unit=_captureGroup createUnit ["B_Soldier_F",_pos,[],2,"NONE"];
  _unit allowDamage false;
  _unit disableAI "ALL";
 };
 _town setVariable ["CTI_TOWN_GROUPS",[_captureGroup],true];
 private _savedTowns=+CTI_Towns;
 /* This synthetic logic town bypasses native Map_Setup, which normally assigns
    CTI_Neigh. Keep the fixture valid for the live strategic capture workers. */
 _town setVariable ["CTI_Neigh",[],true];
 CTI_Towns pushBack _town;
 private _westBefore=west call CTI_CO_FNC_GetTownsResources;
 private _eastBefore=east call CTI_CO_FNC_GetTownsResources;

 private _fsm=_town execFSM ["Addons\Strat_mode\FSM\town_capture.fsm",true];
 private _fsmStart=diag_tickTime;
 /* The native FSM's initial neutral-town grace period is 60 seconds. After it
    initializes, lower its capture meter so the controlled test force only
    needs one real capture cycle. No production FSM code or variables change. */
 waitUntil {sleep 0.5;diag_tickTime>=_fsmStart+62 || {diag_tickTime>_fsmStart+75}};
 _town setVariable ["cti_town_capture",1,true];
 private _captureDeadline=diag_tickTime+20;
 waitUntil {sleep 0.5;(_town getVariable ["cti_town_sideID",-1])==_westID || {diag_tickTime>_captureDeadline}};
 private _captured=(_town getVariable ["cti_town_sideID",-1])==_westID;
 ["native town_capture FSM transfers ownership east to west",_captured,[_town getVariable ["cti_town_sideID",-1],_eastID,_westID,_town getVariable ["cti_town_capture",-1]]] call WA_QA_check;

 private _westAfter=west call CTI_CO_FNC_GetTownsResources;
 private _eastAfter=east call CTI_CO_FNC_GetTownsResources;
 ["captured town increases native west town income",_captured && {_westAfter>_westBefore},[_westBefore,_westAfter,_townValue,CTI_TOWNS_INCOME_RATIO]] call WA_QA_check;
 ["captured town removes native east town income",_captured && {_eastAfter<_eastBefore},[_eastBefore,_eastAfter,_townValue,CTI_TOWNS_INCOME_RATIO]] call WA_QA_check;
 diag_log format ["[WA QA TOWN CAPTURE] captured=%1 owner=%2 westIncome=%3->%4 eastIncome=%5->%6 fsm=%7",_captured,_town getVariable ["cti_town_sideID",-1],_westBefore,_westAfter,_eastBefore,_eastAfter,_fsm];

 CTI_Towns=_savedTowns;
 if (_fsm>0 && {!(completedFSM _fsm)}) then {terminate _fsm;};
 {deleteVehicle _x;} forEach units _captureGroup;
 deleteGroup _captureGroup;
 deleteVehicle _flag;
 deleteVehicle _town;
 deleteGroup _logicGroup;
 WA_QA_townCaptureDone=true;
};
