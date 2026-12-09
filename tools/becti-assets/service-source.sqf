/* Pure service-source choice in native menu order: an own base depot first,
   then a mobile truck that is in this side's cti_service registry. Returns
   [source, mobile] or [] when nothing of this side can serve. */
params ["_depots","_trucks","_owned"];
if (count _depots>0) exitWith {[_depots#0,false]};
private _mine=_trucks select {_x in _owned};
if (count _mine>0) exitWith {[_mine#0,true]};
[]
