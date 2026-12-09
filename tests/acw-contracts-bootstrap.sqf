if (!hasInterface || {!isServer} || {profileName != "ACW_QA"}) exitWith {};
private _deadline = diag_tickTime + 180;
waitUntil {uiSleep 0.2;diag_tickTime > _deadline || {missionNamespace getVariable ["ACW_ready",false]}};
if (!(missionNamespace getVariable ["ACW_ready",false])) exitWith {
 diag_log "[ACW][QA] FAIL CONTRACT_BOOT_READY";
 diag_log "[ACW][QA] DONE contracts init failed";
};
[true] execVM "acw-contracts-qa.sqf";
_deadline = diag_tickTime + 480;
waitUntil {uiSleep 0.5;diag_tickTime > _deadline || {missionNamespace getVariable ["ACW_contractsQADone",false]}};
if (!(missionNamespace getVariable ["ACW_contractsQADone",false])) then {diag_log "[ACW][QA] FAIL CONTRACT_SUITE_TIMEOUT";};
diag_log "[ACW][QA] DONE nine remaining contract types checked";
