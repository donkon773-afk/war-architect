/* Client. Apply the selected kit on a new character and publish that position and loadout are ready. */
params ["_unit", "_origin", "_class", ["_newKit", false], ["_takeLead", false]];
if (!hasInterface || {_unit != player} || {!local _unit}) exitWith {};
if (isRemoteExecuted && {remoteExecutedOwner != 2}) exitWith {};

_unit setRank "SERGEANT";
if (_takeLead && {local group _unit}) then { (group _unit) selectLeader _unit; };
if (_newKit && {isClass (configFile >> "CfgVehicles" >> _class)}) then {
    _unit setUnitLoadout (configFile >> "CfgVehicles" >> _class);
};
A38_PLAYER_CLASS = _class;
A38_SOF_ORIGIN = _origin;
_unit setVariable ["A38_sofReady", true, true];
if (_origin != "") then {
    private _dossier = [_origin] call A38_fnc_sofOrigin;
    if ((_unit getVariable ["A38_sofDossier", ""]) != _origin) then {
        _unit setVariable ["A38_sofDossier", _origin];
        private _gur = _origin == "UA";
        _unit createDiarySubject ["A38SOF", ["Личное дело ССО", "Личное дело ГУР МО"] select _gur];
        _unit createDiaryRecord ["A38SOF", [_dossier select 1, format ["%1, командир полевой группы.<br/><br/>%2", ["Сержант", "Сержант ГУР МО"] select _gur, _dossier select 2]]];
        systemChat (if (_gur) then { "Сержант ГУР МО · группа «Оберег». Личное дело доступно на карте." } else { format ["Сержант ССО · %1. Личное дело доступно на карте.", _dossier select 1] });
    };
};
