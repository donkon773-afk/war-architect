/*
    AWX_fnc_cmChance  (pure)
    Verbatim port of tools/campaign-assets/fn_campaignCMChance.sqf: extra chance that a
    countermeasure breaks an AWX air-defence missile, on top of the engine's own flare
    logic. Grows with launch range, halved for a radar-supported launch, at most 0.25.

    Arguments: 0 <NUMBER> launcher -> aircraft, m, 1 <BOOL> radar-supported launch
    Return: <NUMBER> 0..0.25
*/
params ["_range", ["_tracked", false]];
if !(_range isEqualType 0 && {_tracked isEqualType true}) exitWith { 0 };
((0.02 + 0.23 * ((_range max 0) min 15000) / 15000) * (if (_tracked) then { 0.5 } else { 1 })) min 0.25
