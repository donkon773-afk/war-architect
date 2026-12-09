/*
    AWX_fnc_sideFromName
    Converts a scenario side name to the A3U side value.

    Arguments: 0: <STRING> "rebels" | "occupants" | "invaders"
    Return: <SIDE> teamPlayer | Occupants | Invaders, sideUnknown for anything else.
    Falls back to the vanilla sides (independent, west, east) before A3U has
    defined teamPlayer/Occupants/Invaders (initVarCommon).
*/
params [["_name", "", [""]]];
switch (toLowerANSI _name) do {
    case "rebels": { if (isNil "teamPlayer") then { independent } else { teamPlayer } };
    case "occupants": { if (isNil "Occupants") then { west } else { Occupants } };
    case "invaders": { if (isNil "Invaders") then { east } else { Invaders } };
    default { sideUnknown };
};
