/*
    AWX_fnc_stratLoop  (server, scheduled; from AWX_fnc_stratInit)
    The enemy AI orders strategic strikes. Every Strategic.strikeTick seconds (default
    120, first after 10 minutes) each enemy side that is not played by humans and has
    at least one of tu95 / missiles / ballistic enabled may order one strike:
    - chance per tick 0.25 + aggression/200 (aggressionOccupants / aggressionInvaders);
    - target: the best of AWX_fnc_stratTargets (HQ, airports, military bases, factories,
      known artillery of every hostile side);
    - weapon: preferred order per target kind (ballistic for HQ and artillery, Tu-95 for
      airports and bases, cruise for the rest), falling back to the other enabled kinds;
      AWX_fnc_stratRequest applies budget, cooldown and per-hour limits.
    The side played by humans (player-as-faction) strikes only on the players' order.
*/
if (!isServer) exitWith {};
if (!isNil "AWX_stratLoopRunning") exitWith {};
AWX_stratLoopRunning = true;
private _tick = ([["Strategic", "strikeTick"], 120] call AWX_fnc_cfg) max 30;
private _playerSide = call AWX_fnc_playerSideValue;
["stratLoop: started, tick %1 s", _tick] call AWX_fnc_log;
sleep (([["Strategic", "strikeDelay"], 600] call AWX_fnc_cfg) max 0);
while { isNil "AWX_ended" } do {
    {
        private _side = _x;
        private _kinds = [["tu95", "tu95"], ["cruise", "missiles"], ["ballistic", "ballistic"]] select { [_side, _x select 1] call AWX_fnc_stratEnabled } apply { _x select 0 };
        if (_side != _playerSide && {_kinds isNotEqualTo []}) then {
            private _aggro = [missionNamespace getVariable ["aggressionOccupants", 0], missionNamespace getVariable ["aggressionInvaders", 0]] select (_side == Invaders);
            if (random 1 < 0.25 + _aggro / 200) then {
                private _targets = [_side] call AWX_fnc_stratTargets;
                if (_targets isNotEqualTo []) then {
                    (_targets select 0) params ["_score", "_pos", "_label", "_type"];
                    private _order = call {
                        if (_type in ["hq", "artillery"]) exitWith { ["ballistic", "tu95", "cruise"] };
                        if (_type in ["airport", "milbase"]) exitWith { ["tu95", "cruise", "ballistic"] };
                        ["cruise", "tu95", "ballistic"]
                    };
                    {
                        if (_x in _kinds && {([_side, _x, _pos, objNull, _label] call AWX_fnc_stratRequest) == ""}) exitWith {};
                    } forEach _order;
                };
            };
        };
    } forEach [Occupants, Invaders];
    sleep _tick;
};
AWX_stratLoopRunning = nil;
