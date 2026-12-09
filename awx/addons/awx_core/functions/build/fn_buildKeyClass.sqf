/*
    AWX_fnc_buildKeyClass  (any machine)
    Main object of a structure: the building shown by the placement ghost and destroyed to
    remove the structure. Buildings are vanilla Arma 3 classes; the radar and the air
    defence use the side's A3U faction template (vehicleRadar / vehicleSam / vehiclesAA /
    staticAA), so they match what A3U itself spawns and AWX_fnc_adClass recognises them.

    Arguments: 0 <STRING> structure id, 1 <SIDE>
    Return: <STRING> class name ("" for an unknown id)
*/
params [["_type", "", [""]], ["_side", sideUnknown, [sideUnknown]]];
private _faction = missionNamespace getVariable [["A3A_faction_occ", "A3A_faction_inv"] select (_side == Invaders), createHashMap];
private _first = {
    params ["_keys", "_fallback"];
    private _found = "";
    {
        private _value = _faction getOrDefault [_x, []];
        if (_value isEqualType "") then { _value = [_value] };
        private _i = _value findIf { _x isEqualType "" && {isClass (configFile >> "CfgVehicles" >> _x)} };
        if (_i >= 0) exitWith { _found = _value select _i };
    } forEach _keys;
    [_found, _fallback] select (_found == "")
};
switch (_type) do {
    case "fob": { "Land_Cargo_HQ_V1_F" };
    case "barracks": { "Land_i_Barracks_V1_F" };
    case "lightDepot": { "Land_CarService_F" };
    case "heavyDepot": { "Land_TentHangar_V1_F" };
    case "hangar": { "Land_Hangar_F" };
    case "helipad": { "Land_HelipadSquare_F" };
    case "radar": { [["vehicleRadar"], ["B_Radar_System_01_F", "O_Radar_System_02_F"] select (_side == east)] call _first };
    case "airDefense": { [["vehicleSam", "vehiclesAA", "staticAA"], ["B_SAM_System_03_F", "O_SAM_System_04_F"] select (_side == east)] call _first };
    case "observation": { "Land_Cargo_Patrol_V1_F" };
    case "checkpoint": { "Land_BagBunker_Small_F" };
    default { "" };
}
