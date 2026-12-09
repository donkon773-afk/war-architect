/*
    Isolated SP save/reload QA. NOT automatically installed or started.

    QA-copy integration (never production):
    1. Copy this file to the QA mission root as acw-save-qa.sqf.
    2. Register a CfgFunctions preInit entry with file="acw-save-qa.sqf"; preInit=1;
       The engine passes ["preInit"]. This installs Loaded BEFORE restoration.
    3. After ordinary engine/Zeus checks: [] execVM "acw-save-qa.sqf";
       Wait for ACW_saveQADone. Do not finish the outer QA before this flag.

    Guard: only profile ACW_QA, SP host. Creates one autosave in that isolated profile.
    The test deliberately changes isolated campaign data AFTER saving, then loadGame
    restores the snapshot. No production initializer is called by this harness.
    RPT results use [ACW][QA] PASS/FAIL SAVE_*; completion is SAVE_DONE, not overall DONE.

    API evidence: https://community.bistudio.com/wiki/loadGame
    https://community.bistudio.com/wiki/saveGame
    https://community.bistudio.com/wiki/Arma_3:_Mission_Event_Handlers#SaveGame
*/
private _mode = toUpper (_this param [0,"RUN",[""]]);

ACW_saveQACapture = {
    private _assets = (missionNamespace getVariable ["ACW_assets",[]]) apply {
        [_x,typeOf _x,_x getVariable ["ACW_owned",false],_x getVariable ["ACW_owner",objNull],
            _x getVariable ["ACW_purchased",false],owner _x,group _x]
    };
    private _groups = (missionNamespace getVariable ["ACW_groups",[]]) apply {
        [_x,count units _x,groupOwner _x,_x getVariable ["ACW_owned",false],
            _x getVariable ["ACW_commander",objNull]]
    };
    private _targets = (missionNamespace getVariable ["ACW_targets",[]]) apply {
        [_x select 0,_x select 2,_x select 3,alive (_x select 2)]
    };
    [missionNamespace getVariable ["DCW_SCORE",-1],missionNamespace getVariable ["ACW_intel",-1],
        _targets,_assets,_groups,missionNamespace getVariable ["ACW_campaignInitialized",false],
        count (missionNamespace getVariable ["ACW_mainNodes",[]]),player]
};

if (_mode == "PREINIT") exitWith {
    ACW_saveQAPreInit = true;
    addMissionEventHandler ["SaveGame", {
        params ["_saveType"];
        if ((missionNamespace getVariable ["ACW_saveQAPhase",""]) == "ARMED") then {
            ACW_saveQAExpected = call ACW_saveQACapture;
            ACW_saveQAObservedSave = true;
            ACW_saveQASavedType = _saveType;
            diag_log format ["[ACW][QA] SAVE_SNAPSHOT_CAPTURED type=%1 score=%2 intel=%3 assets=%4 groups=%5", _saveType,
                ACW_saveQAExpected select 0,ACW_saveQAExpected select 1,count (ACW_saveQAExpected select 3),count (ACW_saveQAExpected select 4)];
        };
    }];
    addMissionEventHandler ["Loaded", {
        params ["_saveType"];
        if ((missionNamespace getVariable ["ACW_saveQAPhase",""]) == "ARMED") then {
            // Capture immediately: ordinary campaign ticks may legitimately change scores later.
            ACW_saveQAAtLoad = call ACW_saveQACapture;
            ACW_saveQAPhase = "VERIFY";
            ACW_saveQALoadedType = _saveType;
            ["VERIFY"] execVM "acw-save-qa.sqf";
        };
    }];
};

disableSerialization;
private _assert = {
    params ["_label","_ok",["_detail",""]];
    ACW_saveQAResults pushBack [_label,_ok,_detail];
    diag_log format ["[ACW][QA] %1 %2 %3",["FAIL","PASS"] select _ok,_label,_detail];
};
private _finish = {
    ACW_saveQAPhase = "DONE";
    ACW_saveQADone = true;
    diag_log format ["[ACW][QA] SAVE_DONE checks=%1 failed=%2",count ACW_saveQAResults,{!(_x select 1)} count ACW_saveQAResults];
    if (missionNamespace getVariable ["ACW_QA_allOtherDone",false]) then {[] execVM "acw-finale-qa.sqf";};
};
if (!hasInterface || {!isServer} || {isMultiplayer} || {profileName != "ACW_QA"}) exitWith {
    ACW_saveQAResults = [];
    ["SAVE_ISOLATED_PROFILE",false,[profileName,isMultiplayer]] call _assert;
    call _finish;
};

if (_mode == "VERIFY") exitWith {
    ["SAVE_LOADED_EVENT",true,missionNamespace getVariable ["ACW_saveQALoadedType",""]] call _assert;
    private _tokenMatches = (missionNamespace getVariable ["ACW_saveQAToken",""]) == (uiNamespace getVariable ["ACW_saveQAToken","MISSING"]);
    ["SAVE_MATCHING_SNAPSHOT",_tokenMatches] call _assert;
    private _expected = missionNamespace getVariable ["ACW_saveQAExpected",[]];
    private _actual = missionNamespace getVariable ["ACW_saveQAAtLoad",[]];
    if (count _expected != 8 || {count _actual != 8}) exitWith {
        ["SAVE_SNAPSHOT_PRESENT",false,[count _expected,count _actual]] call _assert;
        call _finish;
    };
    ["SAVE_SCORE",(_actual select 0) == (_expected select 0),[_expected select 0,_actual select 0]] call _assert;
    ["SAVE_INTEL",(_actual select 1) == (_expected select 1),[_expected select 1,_actual select 1]] call _assert;
    ["SAVE_TARGETS_DEAD",(_actual select 2) isEqualTo (_expected select 2),_actual select 2] call _assert;
    ["SAVE_ASSET_COUNT",count (_actual select 3) == count (_expected select 3),count (_actual select 3)] call _assert;
    ["SAVE_ASSET_OWNERSHIP",(_actual select 3) isEqualTo (_expected select 3)] call _assert;
    ["SAVE_GROUP_COUNT",count (_actual select 4) == count (_expected select 4),count (_actual select 4)] call _assert;
    ["SAVE_GROUP_OWNERSHIP",(_actual select 4) isEqualTo (_expected select 4)] call _assert;
    ["SAVE_NO_REINITIALIZATION",(_actual select 5) && {(_actual select 6) == (_expected select 6)} && {(_actual select 7) == (_expected select 7)}] call _assert;
    private _deadline = diag_tickTime + 20;
    waitUntil {
        uiSleep 0.2;
        diag_tickTime > _deadline || {!isNull findDisplay 46 && {!isNull getAssignedCuratorLogic player}
            && {!scriptDone (missionNamespace getVariable ["ACW_zeusServerHandle",scriptNull])}
            && {!scriptDone (missionNamespace getVariable ["ACW_zeusClientHandle",scriptNull])}}
    };
    private _curator = getAssignedCuratorLogic player;
    ["SAVE_ZEUS_ASSIGNMENT",!isNull _curator && {_curator == missionNamespace getVariable ["ACW_curator",objNull]}] call _assert;
    ["SAVE_ZEUS_SERVER_LOOP",!scriptDone (missionNamespace getVariable ["ACW_zeusServerHandle",scriptNull])] call _assert;
    ["SAVE_ZEUS_CLIENT_LOOP",!scriptDone (missionNamespace getVariable ["ACW_zeusClientHandle",scriptNull])] call _assert;
    private _tickBefore = missionNamespace getVariable ["ACW_lastCampaignTick",-1];
    uiSleep 3;
    ["SAVE_CAMPAIGN_LOOP",(missionNamespace getVariable ["ACW_lastCampaignTick",-1]) > _tickBefore] call _assert;
    ["SAVE_HIGH_COMMAND",(missionNamespace getVariable ["ACW_groups",[]]) findIf {!(_x in hcAllGroups player) || {_x getVariable ["ACW_commander",objNull] != player}} < 0] call _assert;
    closeDialog 0;
    if (!isNull findDisplay 312) then {(findDisplay 312) closeDisplay 2;};
    ACW_tab = "campaign";
    [] call ACW_fnc_openUI;
    uiSleep 0.4;
    ["SAVE_OPEN_UI",!isNull findDisplay 8800 && {lbSize ((findDisplay 8800) displayCtrl 8810) > 0}] call _assert;
    closeDialog 0;
    [] call ACW_fnc_zeusOpen;
    _deadline = diag_tickTime + 5;
    waitUntil {uiSleep 0.1;diag_tickTime > _deadline || {!isNull findDisplay 312}};
    ["SAVE_OPEN_ZEUS",!isNull findDisplay 312] call _assert;
    if (!isNull findDisplay 312) then {
        private _vehicles = ACW_assets select {_x isKindOf "LandVehicle" && {alive _x}};
        if (count _vehicles > 0) then {
            private _vehicle = _vehicles select 0;
            private _info = getText (configFile >> "CfgVehicles" >> typeOf _vehicle >> "curatorInfoTypeEmpty");
            private _idd = getNumber (configFile >> _info >> "idd");
            _vehicle spawn ACW_fnc_zeusAttributes;
            _deadline = diag_tickTime + 5;
            waitUntil {uiSleep 0.1;diag_tickTime > _deadline || {_info != "" && {!isNull findDisplay _idd}}};
            ["SAVE_ZEUS_ATTRIBUTES",_info != "" && {!isNull findDisplay _idd}] call _assert;
            if (_info != "" && {!isNull findDisplay _idd}) then {(findDisplay _idd) closeDisplay 2;};
        } else {["SAVE_ZEUS_ATTRIBUTES",false,"No saved vehicle survived"] call _assert;};
    };
    if (!isNull findDisplay 312) then {(findDisplay 312) closeDisplay 2;};
    ["SAVE_KEYS_REATTACHED",(findDisplay 46) getVariable ["ACW_zeusKeysReady",false] && {(findDisplay 46) getVariable ["ACW_keyInstalled",false]}] call _assert;
    call _finish;
};

ACW_saveQADone = false;
ACW_saveQAResults = [];
if (uiNamespace getVariable ["ACW_saveQAInvoked",false]) exitWith {
    ["SAVE_RESTARTED_INSTEAD_OF_LOADED",false,"RUN invoked twice in the same QA process"] call _assert;
    call _finish;
};
["SAVE_PREINIT_HOOK",missionNamespace getVariable ["ACW_saveQAPreInit",false]] call _assert;
if (!(missionNamespace getVariable ["ACW_saveQAPreInit",false])) exitWith {call _finish;};
private _deadline = diag_tickTime + 90;
waitUntil {uiSleep 0.2;diag_tickTime > _deadline || {missionNamespace getVariable ["ACW_ready",false] && {alive player}}};
if (!(missionNamespace getVariable ["ACW_ready",false]) || {!alive player}) exitWith {
    ["SAVE_READY",false] call _assert;
    call _finish;
};
if (count ACW_active > 0) exitWith {
    ["SAVE_NO_ACTIVE_OPERATION",false,"Finish the operation before running the save fixture"] call _assert;
    call _finish;
};
uiNamespace setVariable ["ACW_saveQAInvoked",true];
ACW_saveQAToken = format ["%1-%2",diag_tickTime,random 1e8];
uiNamespace setVariable ["ACW_saveQAToken",ACW_saveQAToken];
closeDialog 0;
if (!isNull findDisplay 312) then {(findDisplay 312) closeDisplay 2;};
player allowDamage false;
player setPosATL ACW_basePos;

// Exercise real purchased ownership when the preceding suite did not purchase a group/car.
DCW_SCORE = 10000;
if (count ACW_groups == 0) then {
    uiSleep 1;
    private _index = ACW_catalog findIf {(_x select 0) == "team_rifle"};
    ["SAVE_GROUP_FIXTURE",[player,_index] call ACW_fnc_buy] call _assert;
};
if ((ACW_assets findIf {_x isKindOf "LandVehicle" && {_x getVariable ["ACW_purchased",false]}}) < 0) then {
    uiSleep 1;
    private _index = ACW_catalog findIf {(_x select 5) == "vehicle" && {(_x select 3) isKindOf "Car"}};
    ["SAVE_VEHICLE_FIXTURE",[player,_index] call ACW_fnc_buy] call _assert;
};
{_x allowDamage false;} forEach ACW_assets;
{
    [_x,"HOLD"] call ACW_fnc_order;
    {_x allowDamage false;_x disableAI "PATH";} forEach units _x;
} forEach ACW_groups;
if ((ACW_targets findIf {_x select 3}) < 0 && {count ACW_targets > 0}) then {
    ((ACW_targets select 0) select 2) setDamage 1;
    [] call ACW_fnc_campaignTick;
};
uiSleep 0.5;
DCW_SCORE = 4321;
ACW_intel = 2;
ACW_saveQAObservedSave = false;
ACW_saveQAPhase = "ARMED";
enableSaving [true,true];
["SAVE_ENABLED",savingEnabled] call _assert;
saveGame;
_deadline = diag_tickTime + 60;
waitUntil {uiSleep 0.1;diag_tickTime > _deadline || {missionNamespace getVariable ["ACW_saveQAObservedSave",false]} || {(missionNamespace getVariable ["ACW_saveQAPhase",""]) != "ARMED"}};
// The saved script resumes here too; Loaded's verification must never trigger another load cycle.
if ((missionNamespace getVariable ["ACW_saveQAPhase",""]) != "ARMED") exitWith {};
if (!(missionNamespace getVariable ["ACW_saveQAObservedSave",false])) exitWith {
    ["SAVE_WRITE_STARTED",false,"SaveGame event did not arrive"] call _assert;
    call _finish;
};
["SAVE_WRITE_STARTED",true,missionNamespace getVariable ["ACW_saveQASavedType",""]] call _assert;
_deadline = diag_tickTime + 60;
waitUntil {uiSleep 0.1;diag_tickTime > _deadline || {!isSaving} || {(missionNamespace getVariable ["ACW_saveQAPhase",""]) != "ARMED"}};
if ((missionNamespace getVariable ["ACW_saveQAPhase",""]) != "ARMED") exitWith {};
if (isSaving) exitWith {["SAVE_WRITE_FINISHED",false,"Saving exceeded 60 seconds"] call _assert;call _finish;};
["SAVE_WRITE_FINISHED",true] call _assert;

// Mutations happen only AFTER the snapshot is complete. A true load must undo all of them.
DCW_SCORE = 1;
ACW_intel = 0;
{_x setVariable ["ACW_owned",false];_x setVariable ["ACW_owner",objNull];} forEach ACW_assets;
{_x setVariable ["ACW_commander",objNull];} forEach ACW_groups;
ACW_assets = [];
ACW_groups = [];
{_x set [3,false];} forEach ACW_targets;
diag_log "[ACW][QA] SAVE_LOAD_REQUEST";
loadGame;
_deadline = diag_tickTime + 60;
waitUntil {uiSleep 0.2;diag_tickTime > _deadline || {(missionNamespace getVariable ["ACW_saveQAPhase",""]) != "ARMED"}};
if ((missionNamespace getVariable ["ACW_saveQAPhase",""]) == "ARMED") then {
    ["SAVE_LOADED_EVENT",false,"loadGame did not restore the snapshot within 60 seconds"] call _assert;
    call _finish;
};
