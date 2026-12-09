params ["_position",["_owner",-1],["_kind",""]];
private _best=createHashMap;private _distance=1e12;
{
 if((_owner<0 || {_x get "owner"==_owner}) && {_kind=="" || {_x get "type"==_kind}})then{
  private _d=_position distance2D(_x get "pos");
  if(_d<_distance)then{_best=_x;_distance=_d;};
 };
}forEach(ACW_war getOrDefault["sectors",[]]);
_best
