/*
    AWX_fnc_stratPlayer  (client, spawned by AWX_fnc_postInit)
    Player-as-faction variant with Strategic.playerStrikes = 1: a player of the scenario
    side gets actions for every strike kind enabled for that side ("Стратегический удар:
    Ту-95 / крылатая / баллистическая ракета"). They are shown within playerStrikeRadius
    (300 m) of PlayerFaction.baseMarker and open the targeting interface
    AWX_fnc_stratTarget (map click + confirmation). The server re-checks everything
    (AWX_fnc_stratRequest) and spends the side's own A3U attack resources.
    Actions are re-added after respawn.
*/
if (!hasInterface) exitWith {};
if !(isClass (missionConfigFile >> "CfgWarArchitectAWX" >> "Strategic")) exitWith {};
if (([["Strategic", "playerStrikes"], 0] call AWX_fnc_cfg) != 1) exitWith {};
private _name = toLowerANSI (["playerSide", "rebels"] call AWX_fnc_cfg);
if !(_name in ["occupants", "invaders"]) exitWith {};
waitUntil { sleep 1; !isNull player && {!isNil "initClientDone"} && {!isNil "AWX_serverReady"} };
if !([player] call AWX_fnc_isPlayerFactionUnit) exitWith {};
AWX_strikeBase = [["PlayerFaction", "baseMarker"], ""] call AWX_fnc_cfg;
AWX_strikeRadius = [["Strategic", "playerStrikeRadius"], 300] call AWX_fnc_cfg;

AWX_stratPlayerActions = {
    params ["_unit"];
    private _side = call AWX_fnc_playerSideValue;
    {
        _x params ["_kind", "_feature", "_label"];
        if ([_side, _feature] call AWX_fnc_stratEnabled) then {
            _unit addAction [format ["<t color='#ff9a3d'>Стратегический удар: %1</t>", _label], { [_this select 3] spawn AWX_fnc_stratTarget }, _kind, 1.2, false, true, "",
                "_this == _target && {AWX_strikeBase == '' || {(_this distance2D getMarkerPos AWX_strikeBase) < AWX_strikeRadius}}"];
        };
    } forEach [["tu95", "tu95", "Ту-95 (Х-555)"], ["cruise", "missiles", "крылатая ракета"], ["ballistic", "ballistic", "баллистическая ракета"]];
};
[player] call AWX_stratPlayerActions;
player addEventHandler ["Respawn", { params ["_unit"]; [_unit] call AWX_stratPlayerActions }];
["stratPlayer: strike actions for %1 at %2", name player, AWX_strikeBase] call AWX_fnc_log;
