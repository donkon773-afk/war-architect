/*
    A38_fnc_baseCreate — the player's starting base at Perth airport.

    The anchor is the perth_airport location of the map config; the exact spot is
    the nearest empty flat ground found at runtime. The base holds the operations
    laptop (reports and saving), an ammunition crate and two faction vehicles.
*/
#include "..\..\a38_macros.hpp"
if (!isServer) exitWith {};

private _perth = A38_SECTORS select (A38_SECTORS findIf { (_x select S_ID) == "W_PERTH" });
private _airport = ((_perth select S_OBJECTS) select { (_x select 0) == "airport" }) select 0;
private _anchor = _airport select 2;
private _pos = _anchor findEmptyPosition [0, 250, "Land_Cargo_HQ_V1_F"];
if (count _pos == 0) then { _pos = +_anchor; };

private _flag = createVehicle ["Flag_NATO_F", _pos, [], 0, "CAN_COLLIDE"];
private _table = createVehicle ["Land_CampingTable_F", _pos vectorAdd [3, 0, 0], [], 0, "CAN_COLLIDE"];
private _laptop = createVehicle ["Land_Laptop_unfolded_F", [0, 0, 0], [], 0, "CAN_COLLIDE"];
_laptop attachTo [_table, [0, 0, 0.6]];
_laptop allowDamage false;
_table allowDamage false;
createVehicle ["Box_NATO_Wps_F", _pos vectorAdd [-3, 2, 0], [], 0, "CAN_COLLIDE"];

private _pool = A38_POOLS select (A38_POOLS findIf { (_x select 0) == A38_ORIGIN });
private _cars = _pool select 4;
for "_i" from 1 to 2 do {
    if (count _cars > 0) then {
        private _vpos = _pos findEmptyPosition [12, 80, _cars select 0];
        if (count _vpos > 0) then { createVehicle [selectRandom _cars, _vpos, [], 0, "NONE"]; };
    };
};

private _m = createMarker ["respawn_west", _pos];
_m setMarkerType "Empty";
private _hq = createMarker ["A38_base", _pos];
_hq setMarkerType "b_hq";
_hq setMarkerText "Штаб: Перт";

A38_HQ_LAPTOP = _laptop;
publicVariable "A38_HQ_LAPTOP";
[_laptop] remoteExec ["A38_fnc_hqActions", 0, _laptop];
["BASE", ["Perth base at %1", _pos]] call A38_fnc_log;
