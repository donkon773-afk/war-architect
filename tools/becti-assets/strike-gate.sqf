/* Pure strategic fire policy; all times/counts are supplied by the owner. */
params ["_ownerAllowed","_ammo","_age","_range","_minimum","_maximum","_targetValue","_friendlyDistance","_safeRadius","_sinceLauncher","_sinceSide","_sideWindowShots","_inFlight","_sinceTarget"];
_ownerAllowed && {_ammo>0} && {_age<=30} && {_range>=_minimum} && {_range<=_maximum} && {_targetValue>=3} && {_friendlyDistance>=_safeRadius} && {_sinceLauncher>=180} && {_sinceSide>=60} && {_sideWindowShots<2} && {_inFlight<2} && {_sinceTarget>=600}
