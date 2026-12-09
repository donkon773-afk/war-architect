/* A field-repair truck remains a valid source only while it is alive,
   server-local, has a live same-side driver, and stays in working range. */
params ["_exists", "_alive", "_local", "_driverAlive", "_sameSide", "_distance", ["_range",20]];
_exists && {_alive} && {_local} && {_driverAlive} && {_sameSide} && {_distance < _range}
