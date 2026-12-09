/*
    A38_fnc_supportFront — how much headquarters can spare at this moment of the war. Pure.

    The multiplier of A38_fnc_supportReact: reinforcements after the landing and a united coalition raise it,
    a threatened Perth, few districts and a front on fire lower it.

    Params: 0 NUMBER campaign phase, 1 NUMBER act stage, 2 NUMBER West unity, 3 NUMBER threat to Perth,
            4 NUMBER NATO sectors, 5 NUMBER of them under attack
    Returns: NUMBER 0.4..1.4
*/
params ["_phase", "_stage", "_unity", "_perth", "_held", "_pressed"];
private _front = 1;
if (_phase != 1) then { _front = _front + 0.2; };
if (_phase == 1 && {_stage >= 3}) then { _front = _front + 0.1; };
if (_unity >= 70) then { _front = _front + 0.1; };
if (_unity < 50) then { _front = _front - 0.2; };
if (_perth >= 60) then { _front = _front - 0.3; };
if (_held <= 3) then { _front = _front - 0.2; };
if (2 * _pressed > _held) then { _front = _front - 0.2; };
(_front max 0.4) min 1.4
