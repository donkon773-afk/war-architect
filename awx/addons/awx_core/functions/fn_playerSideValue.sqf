/*
    AWX_fnc_playerSideValue
    Side the human players fight for in this scenario (CfgWarArchitectAWX.playerSide).

    Return: <SIDE> teamPlayer when playerSide is "rebels" or missing.
*/
private _name = toLowerANSI (["playerSide", "rebels"] call AWX_fnc_cfg);
if !(_name in ["occupants", "invaders"]) then { _name = "rebels" };
[_name] call AWX_fnc_sideFromName
