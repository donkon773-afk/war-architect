/* Pure indirect-fire policy; every time, count and distance is supplied by the owner.
   Intel older than 30 s is refused, matching the missile strike gate. */
params ["_ownerAllowed","_rounds","_salvo","_age","_inRange","_targetValue","_minimumValue","_friendlyMargin","_sincePiece","_pieceInterval","_targetMissions","_maximumMissions","_sinceTarget","_targetInterval"];
_ownerAllowed && {_salvo>0} && {_rounds>=_salvo} && {_age<=30} && {_inRange} && {_targetValue>=_minimumValue} && {_friendlyMargin>=0} && {_sincePiece>=_pieceInterval} && {_targetMissions<_maximumMissions} && {_sinceTarget>=_targetInterval}
