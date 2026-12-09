/*
    AWX_fnc_playerFactionLoadout  (local to the unit)
    Gives a player-faction unit a loadout of the A3U faction template.

    A3U stores template loadouts in the faction hashmap key "loadouts"
    (fn_loadFaction.sqf:49) and registers each one globally as
    A3A_customUnitTypes "loadouts_<occ|inv>_<name>" = [loadouts, traits, props, class]
    (fn_compatibilityLoadFaction.sqf:41-49, fn_registerUnitType.sqf:10), which is
    public, so clients can read it.

    Role: PlayerFaction.role (optional, default "Rifleman"), tier PlayerFaction.tier
    (optional, default "military"); falls back to Rifleman of military / militia / elite,
    then to any registered loadout of that faction.

    Arguments: 0: <OBJECT> unit
    Return: <BOOL> loadout applied
*/
params [["_unit", objNull, [objNull]]];
if (isNull _unit || {isNil "A3A_customUnitTypes"}) exitWith { false };

private _name = toLowerANSI (["playerSide", "rebels"] call AWX_fnc_cfg);
private _key = ["occ", "inv"] select (_name == "invaders");
private _role = [["PlayerFaction", "role"], "Rifleman"] call AWX_fnc_cfg;
private _tier = [["PlayerFaction", "tier"], "military"] call AWX_fnc_cfg;

private _candidates = [
    format ["loadouts_%1_%2_%3", _key, _tier, _role],
    format ["loadouts_%1_military_%2", _key, _role],
    format ["loadouts_%1_military_Rifleman", _key],
    format ["loadouts_%1_militia_Rifleman", _key],
    format ["loadouts_%1_elite_Rifleman", _key]
];
private _faction = missionNamespace getVariable [format ["A3A_faction_%1", _key], createHashMap];
if (_faction isEqualType createHashMap) then {
    private _all = _faction getOrDefault ["loadouts", createHashMap];
    if (_all isEqualType createHashMap) then {
        { _candidates pushBack format ["loadouts_%1_%2", _key, _x] } forEach (keys _all);
    };
};

private _loadout = [];
{
    private _definition = A3A_customUnitTypes getVariable [_x, []];
    if (_definition isEqualType [] && {count _definition > 0} && {(_definition select 0) isEqualType []} && {(_definition select 0) isNotEqualTo []}) exitWith {
        _loadout = selectRandom (_definition select 0);
    };
} forEach _candidates;

if (_loadout isEqualTo []) exitWith {
    ["playerFactionLoadout: no %1 loadout registered (A3A_customUnitTypes)", _key] call AWX_fnc_log;
    false
};
_unit setUnitLoadout _loadout;
_unit selectWeapon (primaryWeapon _unit);
true
