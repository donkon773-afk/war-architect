/*
    A38_fnc_supportReact — what headquarters does on its own about coordinates it has confirmed. Pure.

    At a front of 1: strike aircraft 1 in 6, a helicopter 1 in 5, a detachment near the enemy 1 in 3, otherwise
    nothing. The chances grow and shrink with the front, what headquarters does not have drops out. Together
    they never pass 90%: there is always a chance that nobody comes.

    Params: 0 NUMBER roll 0..1, 1 NUMBER A38_fnc_supportFront, 2 BOOL aircraft can fly, 3 BOOL men can go,
            4 BOOL armour can go with them
    Returns: STRING CAS, HELI, LIGHT, HEAVY or ""
*/
params ["_roll", "_front", "_air", "_ground", "_heavy"];
private _cas = [0, _front / 6] select _air;
private _heli = [0, _front / 5] select _air;
private _men = [0, _front / 3] select _ground;
private _sum = _cas + _heli + _men;
if (_sum > 0.9) then {
    private _cut = 0.9 / _sum;
    _cas = _cas * _cut;
    _heli = _heli * _cut;
    _men = _men * _cut;
};
switch (true) do {
    case (_roll < _cas): { "CAS" };
    case (_roll < _cas + _heli): { "HELI" };
    case (_roll < _cas + _heli + _men): { ["LIGHT", "HEAVY"] select (_heavy && {(_roll - _cas - _heli) >= _men / 2}) };
    default { "" };
}
