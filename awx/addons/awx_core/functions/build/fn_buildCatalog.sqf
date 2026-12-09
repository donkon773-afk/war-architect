/*
    AWX_fnc_buildCatalog  (any machine)
    What a production building offers, from the side's A3U faction template.

    barracks     single soldier and tiered groups (fire team, squad, AT, AA, snipers);
                 "join" goes to the ordering player's group, "defend" defends the area
                 (BIS_fnc_taskDefend), "drop" lands on a temporary drop point by parachute
    lightDepot   basic, light, militia vehicles, trucks, ammo/repair/fuel/medical
    heavyDepot   APCs, IFVs, light tanks, tanks, AA vehicles, artillery
    hangar       CAS, fighters, transport planes, attack UAVs (only on an airfield)
    helipad      light, transport, light attack and attack helicopters

    Infantry costs Build.unitCost per soldier; vehicles cost their A3U resource cost
    (A3A_vehicleResourceCosts, the price A3U charges enemy sides) x Build.vehicleCostMul.

    Arguments: 0 <STRING> structure id, 1 <SIDE>
    Return: <ARRAY> of [label, kind "unit"|"squad"|"vehicle", payload (faction key or class), cost, mode]
*/
params [["_type", "", [""]], ["_side", sideUnknown, [sideUnknown]]];
private _faction = missionNamespace getVariable [["A3A_faction_occ", "A3A_faction_inv"] select (_side == Invaders), createHashMap];
private _unitCost = [["Build", "unitCost"], 10] call AWX_fnc_cfg;
if (_type == "barracks") exitWith {
    private _out = [["Боец — в мою группу", "unit", "unitRifle", _unitCost, "join"]];
    {
        _x params ["_label", "_key", "_size", "_mode"];
        if ((_faction getOrDefault [_key, []]) isNotEqualTo []) then { _out pushBack [_label, "squad", _key, _unitCost * _size, _mode] };
    } forEach [
        ["Огневая группа — в мою группу", "groupTierFireteam", 4, "join"],
        ["Снайперская пара — в мою группу", "groupTierSniper", 2, "join"],
        ["Отделение — оборона района", "groupsTierSquads", 8, "defend"],
        ["Группа ПТ — оборона района", "groupTierAT", 4, "defend"],
        ["Группа ПВО — оборона района", "groupTierAA", 4, "defend"],
        ["Отделение — десант на точку сброса", "groupsTierSquads", 8, "drop"],
        ["Огневая группа — десант на точку сброса", "groupTierFireteam", 4, "drop"]
    ];
    _out
};
private _keys = createHashMapFromArray [
    ["lightDepot", [["vehiclesBasic", "лёгкая"], ["vehiclesLightUnarmed", "лёгкая"], ["vehiclesLightArmed", "лёгкая вооружённая"], ["vehiclesMilitiaCars", "лёгкая"],
        ["vehiclesMilitiaLightArmed", "лёгкая вооружённая"], ["vehiclesTrucks", "грузовик"], ["vehiclesAmmoTrucks", "боеприпасы"], ["vehiclesRepairTrucks", "ремонт"],
        ["vehiclesFuelTrucks", "топливо"], ["vehiclesMedical", "медицина"]]],
    ["heavyDepot", [["vehiclesLightAPCs", "лёгкий БТР"], ["vehiclesAPCs", "БТР"], ["vehiclesIFVs", "БМП"], ["vehiclesLightTanks", "лёгкий танк"], ["vehiclesTanks", "танк"],
        ["vehiclesAA", "ПВО"], ["vehiclesArtillery", "артиллерия"]]],
    ["hangar", [["vehiclesPlanesCAS", "штурмовик"], ["vehiclesPlanesAA", "истребитель"], ["vehiclesPlanesTransport", "транспортный"], ["uavsAttack", "ударный БПЛА"]]],
    ["helipad", [["vehiclesHelisLight", "лёгкий"], ["vehiclesHelisTransport", "транспортный"], ["vehiclesHelisLightAttack", "лёгкий ударный"], ["vehiclesHelisAttack", "ударный"]]]
];
private _mul = [["Build", "vehicleCostMul"], 1] call AWX_fnc_cfg;
private _costs = missionNamespace getVariable ["A3A_vehicleResourceCosts", createHashMap];
private _seen = [];
private _out = [];
{
    _x params ["_key", "_kind"];
    private _list = _faction getOrDefault [_key, []];
    if (_list isEqualType "") then { _list = [_list] };
    {
        if (_x isEqualType "" && {!(_x in _seen)} && {isClass (configFile >> "CfgVehicles" >> _x)} && {!(_x isKindOf "Plane") || {_type == "hangar"}}) then {
            _seen pushBack _x;
            private _name = getText (configFile >> "CfgVehicles" >> _x >> "displayName");
            if (_name == "") then { _name = _x };
            _out pushBack [format ["%1 (%2)", _name, _kind], "vehicle", _x, (_costs getOrDefault [_x, 50]) * _mul, ""];
        };
    } forEach _list;
} forEach (_keys getOrDefault [_type, []]);
_out
