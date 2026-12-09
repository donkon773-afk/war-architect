/* One server-owned curator for the host / logged-in administrator. */
if (!isServer) exitWith {};
if (missionNamespace getVariable ["WA_BECTI_zeusStarted",false]) exitWith {};
WA_BECTI_zeusStarted=true;
// A dynamically created curator must not enter the module initialization
// queue before BI has completed that queue and the postInit functions.
waitUntil {sleep .1;missionNamespace getVariable ["BIS_fnc_init",false]};
private _logic=(createGroup [sideLogic,true]) createUnit ["ModuleCurator_F",[0,0,0],[],0,"NONE"];
_logic setVariable ["Addons",0,true];
// Allow the BI/ACE module initializer to consume Addons=0 before installing
// the explicit validated catalog. No repeated all-addon rebuild per object.
sleep 1;
removeAllCuratorAddons _logic;
_logic addCuratorAddons WA_BECTI_curatorAddons;
{_logic setCuratorCoef [_x,0];} forEach ["place","edit","delete","destroy","group","synchronize"];
_logic addCuratorPoints 1;
removeAllCuratorEditingAreas _logic;removeAllCuratorCameraAreas _logic;
ADMIN_ZEUS=_logic;publicVariable "ADMIN_ZEUS";
diag_log "[WA BECTI ZEUS] module ready; host/admin assignment required";
while {!(missionNamespace getVariable ["CTI_GameOver",false]) && {!isNull _logic}} do {
    if (!isNull getAssignedCuratorUnit _logic) then {
        private _new=((allUnits+vehicles+allMissionObjects "Logic") arrayIntersect (allUnits+vehicles+allMissionObjects "Logic"))-(curatorEditableObjects _logic);
        if (count _new>0) then {_logic addCuratorEditableObjects [_new,false];};
    };
    sleep 5;
};
