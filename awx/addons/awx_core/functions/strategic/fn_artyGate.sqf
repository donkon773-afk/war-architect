/*
    AWX_fnc_artyGate  (pure)
    Fire-mission gate of one physical artillery piece. Port of the checks in
    tools/campaign-assets/fn_campaignArtillery.sqf (120 s piece cooldown, only reported
    contacts no older than the age limit, no friendly unit within 200 m of the impact),
    plus the AWX side-wide rounds-per-hour cap and the piece's real ammunition.

    Arguments:
    0 _now  1 _lastAt (-1 never)  2 _cooldown  3 _firedHour (rounds in the last hour)
    4 _perHour  5 _rounds (rounds requested)  6 _ammo (rounds loaded)  7 _friendlyNear <BOOL>
    8 _inRange <BOOL>  9 _contactAge s  10 _maxAge s
    Return: [ok <BOOL>, reason <STRING>]
*/
params ["_now", "_lastAt", "_cooldown", "_firedHour", "_perHour", "_rounds", "_ammo", "_friendlyNear", "_inRange", "_contactAge", "_maxAge"];
if (_lastAt >= 0 && {_now - _lastAt < _cooldown}) exitWith { [false, "cooldown"] };
if (_rounds < 1 || {_ammo < 1}) exitWith { [false, "ammo"] };
if (_firedHour + (_rounds min _ammo) > _perHour) exitWith { [false, "hourly"] };
if (_contactAge < 0 || {_contactAge > _maxAge}) exitWith { [false, "stale"] };
if (!_inRange) exitWith { [false, "range"] };
if (_friendlyNear) exitWith { [false, "friendly"] };
[true, ""]
