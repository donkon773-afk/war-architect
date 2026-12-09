/* AWX-HEADER
    War Architect - Antistasi Architect (AWX): override of A3A_fnc_assignBossIfNone
    CfgFunctions >> A3A >> OrgPlayers >> assignBossIfNone

    Verbatim copy of Antistasi Ultimate v12.0.3 core\functions\OrgPlayers\fn_assignBossIfNone.sqf
    Copyright (c) 2023 Antistasi Ultimate Team
    Copyright (c) 2023 Socrates (Antistasi Plus)
    Copyright (c) 2019 Barbolani & The Official Antistasi Community
    MIT License - see LICENSE-A3U.txt in this addon for the full permission notice.

    Changes against the original, nothing else:
    - the relative #include of script_component.hpp is absolute (\x\A3A\addons\core\...)
    - the lines between "// AWX-BEGIN" and "// AWX-END" run only when the mission defines
      class CfgWarArchitectAWX; otherwise the original A3U path executes unchanged.
    AWX branch: rebel-only election by AWX_fnc_assignBossAWX.
AWX-HEADER */
#include "\x\A3A\addons\core\script_component.hpp"
FIX_LINE_NUMBERS()
// AWX-BEGIN
// Scenario mode: only rebel-side players can be the rebel commander.
if (isClass (missionConfigFile >> "CfgWarArchitectAWX")) exitWith { _this call AWX_fnc_assignBossAWX };
// AWX-END

if !(isServer) exitWith { Error("Attempted to call server function as non-server") };
params [["_memberForced", false]];

if (!isNil "A3A_electionInProgress") exitWith {};
A3A_electionInProgress = true;

// Don't run if a Boss exists and is still eligible & active
private _electionReason = call {
    if (isNull theBoss || {theBoss isEqualTo ObjNull}) exitWith { "there is no boss" }; // second check is probably unnecessary but better to be safe
    if (_memberForced && !([theBoss] call A3A_fnc_isMember)) exitWith { "the boss is a guest" };
    if !(theBoss getVariable ["eligible", true]) exitWith { "the boss is not eligible" };
    if (theBoss getVariable ["isAFK", false]) exitWith { "the boss is AFK" };
};
if (isNil "_electionReason") exitWith {
    Debug_1("Not attempting to assign new boss - player %1 is the boss", name theBoss);
    A3A_electionInProgress = nil;
};
Info_2("Election triggered because %1. Previous boss was %2", _electionReason, name theBoss);

// Note: allPlayers doesn't work for a while after server startup, so this function isn't used for picking the initial commander
// But we can't use playableUnits because it excludes dead players
private _nextBoss = objNull;
private _bossRank = 0;
{
    private _rp = _x getVariable ["owner", _x];                 // real/original player for remote control
    private _isMember = [_rp] call A3A_fnc_isMember;
    if (_x getVariable ["isAFK", false]) then { Debug_1("Player %1 is AFK", name _rp); continue };
    if !(_rp getVariable ["eligible", true]) then { Debug_1("Player %1 is ineligible", name _rp); continue };
    if (!A3A_guestCommander and !_isMember) then { Debug_1("Player %1 is a guest", name _rp); continue };

    private _rank = ([_rp] call A3A_fnc_numericRank) # 0;
    if (_isMember) then { _rank = _rank + 1000 };
    Debug_2("Player %1 priority %2", name _rp, _rank);
    if (_rank > _bossRank) then {
        _nextBoss = _rp;
        _bossRank = _rank;
    };
} forEach (allPlayers - entities "HeadlessClient_F");

if (!isNull _nextBoss) then
{
    Info_1("Player chosen for Boss: %1", name _nextBoss);
    if (theBoss != _nextBoss) then { [_nextBoss] call A3A_fnc_theBossTransfer };
}
else
{
    Info("Couldn't select a new boss - no eligible candidates.");
    // Remove current boss if any, as they're ineligible
    if (!isNull theBoss) then { [] call A3A_fnc_theBossTransfer };
};

if (isNil "theBoss" || {isNull theBoss}) then {
    theBoss = ObjNull;
    publicVariable "theBoss";
};

A3A_electionInProgress = nil;
