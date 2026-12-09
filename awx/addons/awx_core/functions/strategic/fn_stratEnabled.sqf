/*
    AWX_fnc_stratEnabled
    Feature gate of the strategic weapons and neural air defence (doc section 5b).
    True only when the mission defines CfgWarArchitectAWX >> Strategic and
    Strategic >> <Side> >> <feature> = 1. Every caller exits on false, so a mission
    without the class (or with the feature off) keeps the unchanged A3U behaviour.

    Arguments:
    0: <SIDE> Occupants | Invaders
    1: <STRING> "airDefense" | "tu95" | "missiles" | "ballistic" | "artillery"
    Return: <BOOL>
*/
params [["_side", sideUnknown, [sideUnknown]], ["_feature", "", [""]]];
if !(isClass (missionConfigFile >> "CfgWarArchitectAWX" >> "Strategic")) exitWith { false };
if (isNil "Occupants" || {isNil "Invaders"} || {!(_side in [Occupants, Invaders])}) exitWith { false };
([_side, _feature, 0] call AWX_fnc_stratCfg) == 1
