/*
    AWX_fnc_stratMissile  (where the projectile is local)
    Takes over one projectile launched for an AWX strategic order: tags its side and
    source for IFF, starts the radar proxy (AWX_fnc_cruiseTrack) so air defence can shoot
    it down, and the flight controller (AWX_fnc_stratGuide) unless the flight is native:
    - profile "native": engine artillery flight from doArtilleryFire (e.g. RHS 9K79);
    - an FP-5 projectile owned by the FP-5 mod's own controller (FP5_var_phase set).

    Arguments: 0 projectile, 1 launcher, 2 <SIDE>, 3 <ARRAY> target pos, 4 <STRING> profile
               "cruise" | "ballistic" | "native", 5 <NUMBER> cruise speed, 6 <STRING> label
*/
params ["_p", "_launcher", "_side", "_pos", ["_profile", "cruise"], ["_speed", 250], ["_label", ""]];
if (isNull _p || {!local _p}) exitWith {};
_p setVariable ["AWX_side", _side, true];
_p setVariable ["AWX_source", _launcher, true];
_p setVariable ["AWX_strategic", _profile, true];
AWX_stratLaunched = (missionNamespace getVariable ["AWX_stratLaunched", 0]) + 1;
["strategic: LAUNCH %1 from %2 (%3) to %4 [%5]", typeOf _p, typeOf _launcher, _profile, _pos, _label] call AWX_fnc_log;
[_p, _launcher, _side, _profile == "ballistic" || {_profile == "native" && {(_launcher getVariable ["AWX_stratKind", ""]) == "ballistic"}}] spawn AWX_fnc_cruiseTrack;
if (_profile == "native") exitWith {};
[_p, _pos, _profile, _speed, _label] spawn {
    params ["_p", "_pos", "_profile", "_speed", "_label"];
    sleep 0.5;
    if (isNull _p || {!alive _p}) exitWith {};
    if !(isNil { _p getVariable "FP5_var_phase" }) exitWith { ["strategic: %1 flies under the FP-5 controller", typeOf _p] call AWX_fnc_log };
    [_p, _pos, _profile, _speed, _label] call AWX_fnc_stratGuide;
};
