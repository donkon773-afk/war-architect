/*
    A38_fnc_checksum — Adler-32 style checksum of any serializable value.

    Kept as two numbers below 65521 so float precision never changes the result.

    Params: 0: ANY value
    Returns: [a, b]
*/
params ["_data"];

private _a = 1;
private _b = 0;
{
    _a = (_a + _x) % 65521;
    _b = (_b + _a) % 65521;
} forEach (toArray (str _data));

[_a, _b]
