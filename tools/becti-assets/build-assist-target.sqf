/* Return the first site accepted by the native worker FSM's range filter. */
params ["_workerCenter", "_sitePositions", "_range"];
_sitePositions findIf {(_workerCenter distance2D _x) < _range}
