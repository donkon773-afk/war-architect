/*
    A38_fnc_serverInit — loads or creates the campaign and starts the war simulation.
    Runs once on the server (initServer.sqf).
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};

A38_QA = (["A38_QA", 0] call BIS_fnc_getParamValue) > 0;
// An acceptance run never touches the player's real campaign
A38_KEY = [A38_SAVE_KEY, "A38_CAMPAIGN_QA"] select A38_QA;
A38_KEY_PREV = [A38_SAVE_KEY_PREV, "A38_CAMPAIGN_QA_PREV"] select A38_QA;
A38_DEBUG = A38_QA || {(["A38_Debug", 0] call BIS_fnc_getParamValue) == 1};
A38_TIMESCALE = [[1, 2, 4, 8] select ((["A38_TimeScale", 0] call BIS_fnc_getParamValue) min 3), 8] select A38_QA;
// [max physical formations, men per formation, activation radius infantry, vehicles, air]
A38_PROFILE = [[3, 8, 1000, 1600, 3000], [6, 12, 1300, 2200, 4000], [10, 18, 1600, 2800, 5000]] select ((["A38_Profile", 1] call BIS_fnc_getParamValue) min 2);
A38_INTENSITY_OVERRIDE = [["A38_Intensity", -1] call BIS_fnc_getParamValue, 3] select A38_QA;
A38_ORIGIN = ["AUS", "US", "UK", "USMC", "CA", "FR", "DE", "UA"] select (((["A38_Origin", 0] call BIS_fnc_getParamValue) max 0) min 7);
A38_LLM_ENABLED = (["A38_LLM", 0] call BIS_fnc_getParamValue) == 1;
A38_STRAT_INTERVAL = 300;
// Hostile activity: 0 as the original, 1 raised, 2 high (A38_fnc_activityTick)
A38_ACTIVITY = (["A38_Activity", 1] call BIS_fnc_getParamValue) min 2;
A38_ACT_LAST = [];
// Supply is earned through completed operations. The isolated QA profile has a purchase fixture.
A38_START_FUNDS = [6000, 1500] select A38_QA;
A38_REWARD_RATE = 5;
A38_BUY_MAX_MEN = 16;
A38_BUY_MAX_VEH = 4;
A38_SKILL = 0.5;
A38_EVENT_DEFS = call compile preprocessFileLineNumbers "data\events.sqf";

[] call A38_fnc_factionsResolve;

private _payload = [];
A38_LOADED_FROM = "NEW";
if ((["A38_NewCampaign", 0] call BIS_fnc_getParamValue) == 0 && {!A38_QA}) then {
    _payload = [] call A38_fnc_load;
    if (count _payload > 0) then { A38_LOADED_FROM = "SAVE"; };
};
if (count _payload == 0) then {
    private _defs = call compile preprocessFileLineNumbers "data\sectors.sqf";
    private _start = call compile preprocessFileLineNumbers "data\campaignStart.sqf";
    _payload = [_defs, _start, format ["A38-%1", floor random 1000000]] call A38_fnc_campaignBuild;
};

_payload params ["_meta", "_sectors", "_forms", "_commands", "_politics", "_players", "_ops", "_story"];
// Sector centres belong to the map: a save of an older build follows them, its open operations too.
if (A38_LOADED_FROM == "SAVE") then {
    private _defs = call compile preprocessFileLineNumbers "data\sectors.sqf";
    A38_MAP_CENTRES = createHashMapFromArray (_defs apply { [_x select 0, _x select 3] });
    {
        private _sector = _x;
        private _centre = A38_MAP_CENTRES getOrDefault [_sector select S_ID, []];
        private _old = _sector select S_POS;
        if (count _centre == 3 && {!(_centre isEqualTo _old)}) then {
            _sector set [S_POS, +_centre];
            { if ((_x select OP_SECTOR) == (_sector select S_ID) && {(_x select OP_POS) isEqualTo _old}) then { _x set [OP_POS, +_centre]; }; } forEach _ops;
        };
    } forEach _sectors;
};
A38_META = _meta;
A38_SECTORS = _sectors;
A38_FORMATIONS = _forms;
A38_COMMANDS = _commands;
A38_POLITICS = _politics;
A38_PLAYERS = _players;
A38_OPS = _ops;
A38_STORY = _story;
A38_OPNEXT = _meta select M_OPNEXT;
A38_NOW = _meta select M_NOW;
A38_PHYS = [];
// Wallets are saved beside the campaign under their own key, so the campaign record keeps its layout
A38_WALLETS = [];
A38_EXT = createHashMap;
if (A38_LOADED_FROM == "SAVE") then {
    private _wallet = profileNamespace getVariable [A38_LOADED_KEY + "_WALLET", profileNamespace getVariable [A38_KEY + "_WALLET", []]];
    if (_wallet isEqualType []) then {
        A38_WALLETS = _wallet select { _x isEqualType [] && {count _x == 2} && {(_x select 0) isEqualType ""} && {(_x select 1) isEqualType 0} };
    };
    private _extension = profileNamespace getVariable [A38_LOADED_KEY + "_SOF", []];
    private _refused = "no record";
    if (_extension isEqualType [] && {count _extension == 2}) then {
        _refused = "checksum mismatch";
        _extension params ["_extensionBody", "_extensionChecksum"];
        if (_extensionBody isEqualType [] && {count _extensionBody == 3} && {([_extensionBody] call A38_fnc_checksum) isEqualTo _extensionChecksum}) then {
            _extensionBody params ["_extensionCampaign", "_extensionSave", "_extensionRows"];
            _refused = format ["campaign %1, save %2, expected %3, %4", _extensionCampaign, _extensionSave, _meta select M_ID, _meta select M_SAVES];
            if (_extensionCampaign isEqualTo (_meta select M_ID) && {_extensionSave isEqualTo (_meta select M_SAVES)} && {_extensionRows isEqualType []}) then {
                _refused = "";
                {
                    if (_x isEqualType [] && {count _x == 2}) then {
                        _x params ["_key", "_value"];
                        if ((_key in ["SOF", "SOF_STORY", "SOF_ACT", "SOF_FREE", "SOF_AIR", "SUPPORT", "BASES", "PURCHASES", "WORLD"] && {_value isEqualType []})
                            || {_key isEqualTo "SOF_STRIKE_DENIED_UNTIL" && {_value isEqualType 0} && {_value >= 0} && {_value <= (_meta select M_NOW) + 3600}}) then {
                            A38_EXT set [_key, _value];
                        };
                    };
                } forEach _extensionRows;
            };
        };
    };
    if (_refused != "") then { ["LOAD", ["%1_SOF rejected: %2. Groups, stages, support and bases start empty", A38_LOADED_KEY, _refused]] call A38_fnc_log; };
};
A38_EVENTS = [];
A38_LASTCOMBAT = [];
A38_PENDING_EVENTS = [];
A38_SAVE_REQUEST = false;
A38_RUNNING = true;
{
    _x set [F_PHYS, false];
    // Player command timers are session-local. Return old assignments to West command.
    if ((_x select F_CMD) == "PLAYER") then { _x set [F_CMD, "WCOM"]; };
} forEach A38_FORMATIONS;

setDate (_meta select M_DATE);
[] call A38_fnc_syncSides;
[] call A38_fnc_baseCreate;
[] call A38_fnc_sofLogisticsInit;
[] call A38_fnc_sofWorldInit;
[] call A38_fnc_sofRadioInit;
[] call A38_fnc_supportInit;
[] call A38_fnc_flagInit;
[] call A38_fnc_sofStoryInit;
// Publish the opening objectives before a player can open the tablet.
[] call A38_fnc_sofStoryTick;

["INIT", ["campaign %1 from %2: %3 sectors, %4 formations, %5 operations, %6 players, time %7 s, origin %8, LLM %9, QA %10", _meta select M_ID, A38_LOADED_FROM, count A38_SECTORS, {_x select F_ALIVE} count A38_FORMATIONS, count A38_OPS, count A38_PLAYERS, round A38_NOW, A38_ORIGIN, A38_LLM_ENABLED, A38_QA]] call A38_fnc_log;
[[[A38_NOW, "SYSTEM", "", ["Кампания создана. Ноябрь 2038 года.", "Кампания загружена из сохранения."] select (A38_LOADED_FROM == "SAVE"), 0]]] call A38_fnc_handleEvents;

[] call A38_fnc_playersPublish;
[] call A38_fnc_walletPublish;
publicVariable "A38_OPS";
publicVariable "A38_STORY";
[] call A38_fnc_publish;
A38_READY = true;
publicVariable "A38_READY";

addMissionEventHandler ["Ended", {
    A38_RUNNING = false;
    [] call A38_fnc_save;
}];
addMissionEventHandler ["HandleDisconnect", {
    params ["_unit", "_id", "_uid"];
    if (_uid != "" && {!isNull _unit} && {alive _unit} && {!(_unit isKindOf "HeadlessClient_F")}) then {
        [_unit, _uid] call A38_fnc_playerRecord;
    };
    false
}];
// A new body knows nothing of the group its player picked. The profile is the record, the old body the fallback.
// A group local to the server takes its leader here, one local to the player in his Respawn handler.
addMissionEventHandler ["EntityRespawned", {
    params ["_new", "_old"];
    if (!isPlayer _new) exitWith {};
    private _uid = getPlayerUID _new;
    private _row = (A38_EXT getOrDefault ["SOF", []]) select { (_x select 0) == _uid };
    private _origin = if (count _row > 0) then { (_row select 0) select 1 } else { _old getVariable ["A38_sofOrigin", ""] };
    if (_origin != "") then { _new setVariable ["A38_sofOrigin", _origin, true]; };
    private _group = group _new;
    if (local _group && {((units _group) findIf { (_x getVariable ["A38_sofUid", ""]) == _uid }) >= 0}) then { _group selectLeader _new; };
}];
"A38_SAVE_REQUEST" addPublicVariableEventHandler { A38_SAVE_REQUEST = true; };

// Multi-Agent Combat Simulator: AI agents command the sides, run the campaign and voice the NPCs (off without the mod)
[] call A38_fnc_macsInit;

// Full Zeus for the host or every player (A38_Zeus parameter); curators are handed out on join (initPlayerServer.sqf)
[] call A38_fnc_zeusInit;

[] spawn A38_fnc_serverLoop;
