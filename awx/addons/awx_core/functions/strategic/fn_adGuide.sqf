/*
    AWX_fnc_adGuide  (where the missile is local, scheduled; from AWX_fnc_adFired)
    Keeps an AWX air-defence missile on its radar-tracked target ("data link"): while
    an own-side radar still authorizes the target (AWX_adAuthorized, refreshed by
    AWX_fnc_adLoop every 0.5 s) the missile is re-bound with setMissileTarget. When the
    radar track is lost the missile continues on its own seeker; it is never steered
    or given synthetic damage. Registers the missile for AWX_fnc_adCountermeasure and
    adds the countermeasure handler to the target aircraft once per machine.

    Arguments: 0 <OBJECT> missile, 1 <OBJECT> launcher, 2 <OBJECT> target, 3 <BOOL> radar-supported
*/
params ["_p", "_v", "_t", ["_external", false]];
if (isNil "AWX_adMissiles") then { AWX_adMissiles = [] };
AWX_adMissiles = (AWX_adMissiles select { alive (_x select 0) }) + [[_p, _v, _t]];
if (!(_t getVariable ["AWX_cmEH", false]) && {!(_t getVariable ["AWX_cruise", false])}) then {
    _t setVariable ["AWX_cmEH", true];
    _t addEventHandler ["Fired", { _this call AWX_fnc_adCountermeasure }];
};
private _deadline = time + 180;
while { alive _p && {alive _t} && {time < _deadline} && {!(_p getVariable ["AWX_cmBroken", false])} } do {
    if (_external && {((_v getVariable ["AWX_adAuthorized", []]) findIf { (_x select 0) == _t }) >= 0} && {(missileTarget _p) != _t}) then {
        _p setMissileTarget _t;
    };
    sleep 0.5;
};
