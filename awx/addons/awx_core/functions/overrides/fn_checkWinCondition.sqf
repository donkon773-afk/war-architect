/* AWX-HEADER
    War Architect - Antistasi Architect (AWX): override of A3A_fnc_checkWinCondition
    CfgFunctions >> A3A >> Base >> checkWinCondition

    Verbatim copy of Antistasi Ultimate v12.0.3 core\functions\Base\fn_checkWinCondition.sqf
    Copyright (c) 2023 Antistasi Ultimate Team
    Copyright (c) 2023 Socrates (Antistasi Plus)
    Copyright (c) 2019 Barbolani & The Official Antistasi Community
    MIT License - see LICENSE-A3U.txt in this addon for the full permission notice.

    Changes against the original, nothing else:
    - the relative #include of script_component.hpp is absolute (\x\A3A\addons\core\...)
    - the lines between "// AWX-BEGIN" and "// AWX-END" run only when the mission defines
      class CfgWarArchitectAWX; otherwise the original A3U path executes unchanged.
    AWX branch: native victory only when Conditions.nativeVictory = 1; inverted for playerSide occupants/invaders.
AWX-HEADER */
#include "\x\A3A\addons\core\script_component.hpp"
FIX_LINE_NUMBERS()
// AWX-BEGIN
// Scenario mode: custom outcomes run in AWX_fnc_conditionsLoop; AWX_fnc_nativeCheck decides
// whether the native A3U rule below runs (rebel players) or is evaluated inverted (player-as-faction).
if (isClass (missionConfigFile >> "CfgWarArchitectAWX") && {!(["win"] call AWX_fnc_nativeCheck)}) exitWith {};
// AWX-END

private _factionMoney = server getVariable ["resourcesFIA",0];
private _hr = server getVariable ["hr",0];
private _victoryZones = airportsX + milbases + outposts + resourcesX + factories + seaports;
private _victoryZonesLogistical = airportsX + milbases + seaports;
private _popTotal = 0;
private _popReb = 0;
private _popGov = 0;
private _popMajority = 0;
private _resourcesCount = count (resourcesX);
private _economicCalculation = (_resourcesCount * 100000);
private _missingMoney = ((_economicCalculation - _factionMoney) call BIS_fnc_numberText) splitString " " joinString ",";

{
    private _city = _x;
    private _cityData = A3A_townData get _city;
    _cityData params ["_numCiv", "_numVeh", "_supportGov", "_supportReb"];

    _popTotal = _popTotal + _numCiv;

    _popReb = _popReb + (_numCiv * (_supportReb / 100));
    _popGov = _popGov + (_numCiv * (_supportGov / 100));
} forEach citiesX;

_popMajority = _popTotal * 0.75;

private _resourcesTotal = count (resourcesX);
private _resourcesOwned = ({sidesX getVariable [_x,sideUnknown] isEqualTo teamPlayer} count (resourcesX));

private _factoriesTotal = count (factories);
private _factoriesOwned = ({sidesX getVariable [_x,sideUnknown] isEqualTo teamPlayer} count (factories));

private _outpostsTotal = count (outposts);
private _outpostsOwned = ({sidesX getVariable [_x,sideUnknown] isEqualTo teamPlayer} count (outposts));

private _seaportsTotal = count (seaports);
private _seaportsOwned = ({sidesX getVariable [_x,sideUnknown] isEqualTo teamPlayer} count (seaports));

private _milbasesTotal = count (milbases);
private _milbasesOwned = ({sidesX getVariable [_x,sideUnknown] isEqualTo teamPlayer} count (milbases));

private _airportsTotal = count (airportsX);
private _airportsOwned = ({sidesX getVariable [_x,sideUnknown] isEqualTo teamPlayer} count (airportsX));

switch (victoryCondition) do
{
    //Normal Victory
    case 0:
    {
        if ((_popReb > _popGov) && {({sidesX getVariable [_x,sideUnknown] isEqualTo teamPlayer} count (airportsX + milbases)) isEqualTo count (airportsX + milbases)}) then {
            isNil {["ended", true] call A3A_fnc_writebackSaveVar};
            ["End1",true,true,true,true] remoteExec ["BIS_fnc_endMission"];
        } else {
            isNil { [format [localize "STR_A3AU_victory_condition_check" + localize "STR_A3AU_victory_type_normal"],format [localize "STR_A3AU_victory_condition_not_met" + localize "STR_A3AU_victory_condition_normal_victory_info", (round _popReb),(round _popGov),_milbasesOwned,_milbasesTotal,_airportsOwned,_airportsTotal], true] call A3A_fnc_customHint };
        };
    };

    //Total Victory
    case 1:
    {
        if ((_popReb > _popGov) && {({sidesX getVariable [_x,sideUnknown] isEqualTo teamPlayer} count (_victoryZones)) isEqualTo count (_victoryZones)}) then {
            isNil {["ended", true] call A3A_fnc_writebackSaveVar};
            ["totalVictory",true,true,true,true] remoteExec ["BIS_fnc_endMission"];
        } else {
            isNil { [format [localize "STR_A3AU_victory_condition_check" + localize "STR_A3AU_victory_type_total"],format [localize "STR_A3AU_victory_condition_not_met" + localize "STR_A3AU_victory_condition_total_victory_info", (round _popReb),(round _popGov),_resourcesOwned,_resourcesTotal,_factoriesOwned,_factoriesTotal,_outpostsOwned,_outpostsTotal,_seaportsOwned,_seaportsTotal,_milbasesOwned,_milbasesTotal,_airportsOwned,_airportsTotal], true] call A3A_fnc_customHint };
        };
    };

    //Economic Victory
    case 2:
    {
        if (_factionMoney >= _economicCalculation) then {
            isNil {["ended", true] call A3A_fnc_writebackSaveVar};
            ["economicVictory",true,true,true,true] remoteExec ["BIS_fnc_endMission"];
        } else {
            isNil { [format [localize "STR_A3AU_victory_condition_check" + localize "STR_A3AU_victory_type_economic"],format [localize "STR_A3AU_victory_condition_not_met" + localize "STR_A3AU_victory_condition_missing_money", _missingMoney, A3A_faction_civ get "currencySymbol"], true] call A3A_fnc_customHint };
        };
    };

    //Logistical Victory
    case 3:
    {
        if (({sidesX getVariable [_x,sideUnknown] isEqualTo teamPlayer} count (_victoryZonesLogistical) ) isEqualTo count (_victoryZonesLogistical)) then {
            isNil { ["ended", true] call A3A_fnc_writebackSaveVar };
            ["logisticalVictory",true,true,true,true] remoteExec ["BIS_fnc_endMission"];
        } else {
            isNil { [format [localize "STR_A3AU_victory_condition_check" + localize "STR_A3AU_victory_type_logistical"],format [localize "STR_A3AU_victory_condition_not_met" + localize "STR_A3AU_victory_condition_logistical_victory_info",_seaportsOwned,_seaportsTotal,_milbasesOwned,_milbasesTotal,_airportsOwned,_airportsTotal], true] call A3A_fnc_customHint };
        };
    };

    //Political Victory (Over 75% population Support)
    case 4:
    { 
        if (_popReb >= _popMajority) then {
            isNil {["ended", true] call A3A_fnc_writebackSaveVar};
            ["politicalVictory",true,true,true,true] remoteExec ["BIS_fnc_endMission"];
        } else {
            isNil { [format [localize "STR_A3AU_victory_condition_check" + localize "STR_A3AU_victory_type_political"],format [localize "STR_A3AU_victory_condition_not_met" + localize "STR_A3AU_victory_condition_missing_support",_popTotal,(round _popGov),(round _popReb)], true] call A3A_fnc_customHint };
        };
    };

    default {Error_1("Victory condition was not recognized. Condition given: %1", victoryCondition)};
};