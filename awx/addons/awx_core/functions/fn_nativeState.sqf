/*
    AWX_fnc_nativeState
    Evaluates the native A3U victory / loss rule chosen in the A3U params
    (victoryCondition 0..4, lossCondition 0..3) WITHOUT ending the mission.
    Used for the player-as-faction variant, where a native rebel victory is the
    player's defeat and a native rebel loss is the player's victory.

    Derived from Antistasi Ultimate v12.0.3 core\functions\Base\fn_checkWinCondition.sqf
    and fn_checkLossCondition.sqf
    Copyright (c) 2023 Antistasi Ultimate Team
    Copyright (c) 2023 Socrates (Antistasi Plus)
    Copyright (c) 2019 Barbolani & The Official Antistasi Community
    MIT License - see LICENSE-A3U.txt in this addon for the full permission notice.

    Arguments: 0: <STRING> "win" (rebel victory rule) | "loss" (rebel loss rule)
    Return: <BOOL> rule satisfied
*/
params [["_mode", "win", [""]]];

private _factionMoney = server getVariable ["resourcesFIA", 0];
private _hr = server getVariable ["hr", 0];
private _isReb = { sidesX getVariable [_this, sideUnknown] isEqualTo teamPlayer };

private _popTotal = 0;
private _popKilled = 0;
private _popReb = 0;
private _popGov = 0;
{
    private _city = _x;
    private _cityData = A3A_townData get _city;
    if (isNil "_cityData") then { continue };
    _cityData params ["_numCiv", "_numVeh", "_supportGov", "_supportReb"];
    _popTotal = _popTotal + _numCiv;
    if (_mode == "loss" && {_city in destroyedSites}) then { _popKilled = _popKilled + _numCiv; continue };
    _popReb = _popReb + (_numCiv * (_supportReb / 100));
    _popGov = _popGov + (_numCiv * (_supportGov / 100));
} forEach citiesX;

if (_mode == "win") exitWith {
    private _victoryZones = airportsX + milbases + outposts + resourcesX + factories + seaports;
    private _logistical = airportsX + milbases + seaports;
    switch (victoryCondition) do {
        case 0: { (_popReb > _popGov) && {({_x call _isReb} count (airportsX + milbases)) == count (airportsX + milbases)} };
        case 1: { (_popReb > _popGov) && {({_x call _isReb} count _victoryZones) == count _victoryZones} };
        case 2: { _factionMoney >= (count resourcesX) * 100000 };
        case 3: { ({_x call _isReb} count _logistical) == count _logistical };
        case 4: { _popReb >= _popTotal * 0.75 };
        default { false };
    };
};

private _tierWarHRloss = missionNamespace getVariable ["A3U_setting_tierWarHRLoss", 3];
switch (lossCondition) do {
    case 0: { _popKilled > (_popTotal / 3) };
    case 1: { _hr <= 0 && {tierWar >= _tierWarHRloss} };
    case 2: { _factionMoney <= 0 };
    case 3: { (_factionMoney <= 0) || {_hr <= 0} || {_popKilled > (_popTotal / 3)} };
    default { false };
};
