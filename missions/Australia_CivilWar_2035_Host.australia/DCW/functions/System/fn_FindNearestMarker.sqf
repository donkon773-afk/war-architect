params["_pos",["_excludeTheClosest",true],["_compoundState","neutral"]];
if(!isServer)then{MARKERS=[missionNamespace,"MARKERS",[]]call BIS_fnc_getServerVariable;};
private _best=[];private _distance=1e12;
{
 private _d=(_x select 1)distance2D _pos;
 if((_compoundState=="any" || {_x select 12==_compoundState}) && {!_excludeTheClosest || {_d>300}} && {_d<_distance})then{_best=_x;_distance=_d;};
}forEach(missionNamespace getVariable["MARKERS",[]]);
_best
