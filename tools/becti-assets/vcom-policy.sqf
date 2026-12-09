/* BECTI keeps the native economy/order FSM and delegates autonomous squad
   combat to VCOM. Lock vehicle theft off so VCOM cannot take assets away from
   BECTI's factory/economy ownership; keep only the two configured CTI sides.
   VCOM artillery stays as VCOM configures it: NeroOP_fnc_bectiArtillery yields
   any piece that fired without a War Architect request, per piece. */
if (!isServer || {!isClass(configFile >> "CfgPatches" >> "VCOM_AI")}) exitWith {
 if (isServer) then {missionNamespace setVariable ["WA_BECTI_vcomPolicyReady",true];};
};
private _deadline=diag_tickTime+60;
waitUntil {
 sleep .1;
(!isNil "CBA_settings_fnc_set") && {!isNil "VCM_ActivateAI"} && {!isNil "VCM_StealVeh"}
 || {diag_tickTime>_deadline}
};
if (isNil "CBA_settings_fnc_set" || {isNil "VCM_StealVeh"}) exitWith {
 diag_log "[WA BECTI VCOM] settings unavailable; refusing to report policy ready";
 missionNamespace setVariable ["WA_BECTI_vcomPolicyReady",false,true];
};
private _settings=[
 ["VCM_ActivateAI",true],
 ["VCM_SIDEENABLED",[west,east]],
 ["VCM_StealVeh",false]
];
private _setResults=[];
{
 private _name=_x#0;private _value=_x#1;
 private _set=[_name,_value,100,"server",false] call CBA_settings_fnc_set;
 _setResults pushBack [_name,_set,missionNamespace getVariable [_name,"<unset>"]];
} forEach _settings;
private _ready=missionNamespace getVariable ["VCM_ActivateAI",false]
 && {!(missionNamespace getVariable ["VCM_StealVeh",true])}
 && {(missionNamespace getVariable ["VCM_SIDEENABLED",[]]) isEqualTo [west,east]};
missionNamespace setVariable ["WA_BECTI_vcomPolicyReady",_ready,true];
diag_log format ["[WA BECTI VCOM] policyReady=%1 active=%2 sides=%3 steal=%4 artillery=%5 results=%6",
 _ready,missionNamespace getVariable ["VCM_ActivateAI","<unset>"],
 missionNamespace getVariable ["VCM_SIDEENABLED","<unset>"],
 missionNamespace getVariable ["VCM_StealVeh","<unset>"],
 missionNamespace getVariable ["VCM_ARTYENABLE","<unset>"],_setResults];
