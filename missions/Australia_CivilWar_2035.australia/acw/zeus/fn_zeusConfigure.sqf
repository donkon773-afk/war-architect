/* Server-only, idempotent. No shared add-on or player's global settings are changed. */
params ["_curator"];
if (!isServer || {isNull _curator}) exitWith {false};
_curator setVariable ["Addons", 3, true];
_curator addCuratorAddons activatedAddons;
{
    _curator setCuratorCoef [_x, 0];
} forEach ["place", "edit", "delete", "destroy", "group", "synchronize"];
_curator setCuratorWaypointCost 0;
_curator addCuratorPoints 1;
removeAllCuratorEditingAreas _curator;
removeAllCuratorCameraAreas _curator;
_curator setCuratorCameraAreaCeiling 100000;
_curator allowCuratorLogicIgnoreAreas true;
if !(_curator getVariable ["ACW_zeusCostEH", false]) then {
    _curator setVariable ["ACW_zeusCostEH", true];
    _curator addEventHandler ["CuratorObjectRegistered", {
        params ["_curator", "_classes"];
        _classes apply {[true, 0, 0]}
    }];
};
{
    [_curator, _x, ["%ALL"]] call BIS_fnc_setCuratorAttributes;
} forEach ["object", "player", "group", "waypoint", "marker"];
true
