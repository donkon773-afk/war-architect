/*
    AWX_fnc_buildPool  (meaningful on the server; A3U keeps enemy resources there)
    A3U resource pool that pays for player-side construction or production.
    Structures and drop points: Build.pool ("defence" by default, or "attack").
    Units and vehicles: always "attack" (the same pool A3U spends on attacks and supports).

    Arguments: 0 <SIDE> Occupants | Invaders, 1 <STRING> "build" | "produce"
    Return: [<STRING> pool name for A3A_fnc_addEnemyResources, <NUMBER> current value]
*/
params [["_side", sideUnknown, [sideUnknown]], ["_use", "build", [""]]];
private _pool = if (_use == "build") then { toLowerANSI ([["Build", "pool"], "defence"] call AWX_fnc_cfg) } else { "attack" };
if !(_pool in ["defence", "attack"]) then { _pool = "defence" };
private _var = format ["A3A_resources%1%2", ["Attack", "Defence"] select (_pool == "defence"), ["Occ", "Inv"] select (_side == Invaders)];
[_pool, missionNamespace getVariable [_var, 0]]
