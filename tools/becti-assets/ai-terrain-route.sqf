/* Bounded A* terrain fallback for ground columns whose road graph is missing.
   Prefer low, gentle ground; reject water and very steep cells. */
params ["_from","_to","_side",["_resolution",250]];
if (!canSuspend || {count _from<2} || {count _to<2} || {surfaceIsWater _to}) exitWith {[[],false]};
if !(_resolution in [125,250]) then {_resolution=250;};
private _step=_resolution;private _world=worldSize;private _cells=ceil(_world/_step)+1;
private _range=_from distance2D _to;private _margin=(1500 max (_range*.22)) min 6000;
private _minGX=(floor((((_from#0) min (_to#0))-_margin)/_step)) max 0;
private _maxGX=(ceil((((_from#0) max (_to#0))+_margin)/_step)) min (_cells-1);
private _minGY=(floor((((_from#1) min (_to#1))-_margin)/_step)) max 0;
private _maxGY=(ceil((((_from#1) max (_to#1))+_margin)/_step)) min (_cells-1);
private _startX=round((_from#0)/_step);private _startY=round((_from#1)/_step);
private _goalX=round((_to#0)/_step);private _goalY=round((_to#1)/_step);
if (_startX<_minGX || {_startX>_maxGX} || {_startY<_minGY} || {_startY>_maxGY} || {_goalX<_minGX} || {_goalX>_maxGX} || {_goalY<_minGY} || {_goalY>_maxGY}) exitWith {[[],false]};
private _start=_startX+_startY*_cells;private _goal=_goalX+_goalY*_cells;
private _point={params ["_node"];private _x=_node mod _cells;private _y=floor(_node/_cells);[_x*_step,_y*_step,0]};
private _bridgeAt={params ["_p"];(_p nearRoads 18) findIf {private _info=getRoadInfo _x;count _info>7 && {_info param [8,false]}}>=0};
private _sampleRisk={
 params ["_p",["_endpoint",false]];
 if (surfaceIsWater _p && {!([_p] call _bridgeAt)}) exitWith {1e9};
 private _normalZ=(surfaceNormal _p)#2;
 if (_normalZ<.72 && {!_endpoint}) exitWith {1e9};
 private _height=getTerrainHeightASL _p;
 (((_height-180) max 0)*2.4)+(((.94-_normalZ) max 0)*1100)
};
private _riskCache=createHashMap;
private _riskNode={params ["_node"];private _key=str _node;private _risk=_riskCache getOrDefault [_key,-1];if (_risk>=0) exitWith {_risk};_risk=[[_node] call _point,_node in [_start,_goal]] call _sampleRisk;_riskCache set [_key,_risk];_risk};
private _startRisk=[_from,true] call _sampleRisk;private _goalRisk=[_to,true] call _sampleRisk;
if (_startRisk>=1e9 || {_goalRisk>=1e9}) exitWith {diag_log format ["[WA BECTI TERRAIN] INVALID_ENDPOINT from=%1 to=%2",_from,_to];[[],false]};
private _cost=createHashMap;private _parent=createHashMap;private _closed=createHashMap;private _heap=[];
_cost set [str _start,0];_parent set [str _start,-1];
[_heap,[_from distance2D _to,_start,0]] call NeroOP_fnc_campaignHeap;
private _found=false;private _steps=0;private _until=diag_tickTime+1.1;
private _dirs=[[-1,-1],[-1,0],[-1,1],[0,-1],[0,1],[1,-1],[1,0],[1,1]];
while {count _heap>0 && {!_found} && {_steps<10000} && {diag_tickTime<_until}} do {
 private _head=[_heap,[]] call NeroOP_fnc_campaignHeap;private _node=_head#1;private _key=str _node;
 if (!(_closed getOrDefault [_key,false]) && {(_head#2)==(_cost getOrDefault [_key,1e12])}) then {
  _closed set [_key,true];_steps=_steps+1;
  if (_node==_goal) then {_found=true;} else {
   private _gx=_node mod _cells;private _gy=floor(_node/_cells);private _here=[_node] call _point;private _hereRisk=[_node] call _riskNode;
   if (_hereRisk<1e9) then {
    {
     private _nx=_gx+(_x#0);private _ny=_gy+(_x#1);
     if (_nx>=_minGX && {_nx<=_maxGX} && {_ny>=_minGY} && {_ny<=_maxGY}) then {
      private _next=_nx+_ny*_cells;private _nextKey=str _next;
      if !(_closed getOrDefault [_nextKey,false]) then {
       private _nextPoint=[_next] call _point;private _nextRisk=[_next] call _riskNode;
       if (_nextRisk<1e9) then {
        private _mid=[((_here#0)+(_nextPoint#0))*.5,((_here#1)+(_nextPoint#1))*.5,0];private _midRisk=[_mid,false] call _sampleRisk;
        if (_midRisk<1e9) then {
         private _heightDelta=abs((getTerrainHeightASL _here)-(getTerrainHeightASL _nextPoint));
         private _stepCost=(_here distance2D _nextPoint)+((_hereRisk+_nextRisk)*.5)+_midRisk*.5+_heightDelta*.4;
         private _newCost=(_cost getOrDefault [_key,1e12])+_stepCost;
         if (_newCost<(_cost getOrDefault [_nextKey,1e12])) then {
          _cost set [_nextKey,_newCost];_parent set [_nextKey,_node];
          [_heap,[_newCost+(_nextPoint distance2D _to),_next,_newCost]] call NeroOP_fnc_campaignHeap;
         };
        };
       };
      };
     };
    } forEach _dirs;
   };
  };
 };
 if (_steps mod 40==0) then {sleep .001;};
};
private _complete=_found;
if (!_complete) then {
 // If the full goal is beyond the bounded search, keep the safest reachable
 // frontier that makes progress. The caller moves there and requests a fresh
 // route from the new position instead of waiting forever or cutting across a hill.
  private _frontier=-1;private _bestProgress=80;private _lateralFrontier=-1;private _lateralScore=1e12;private _startDistance=_from distance2D _to;
 {
  if (_closed getOrDefault [_x,false]) then {
   private _candidate=parseNumber _x;
   if (_candidate!=_start) then {
     private _candidatePoint=[_candidate] call _point;private _goalDistance=_candidatePoint distance2D _to;private _progress=_startDistance-_goalDistance;
    if (_progress>_bestProgress) then {_frontier=_candidate;_bestProgress=_progress;};
     // A mountain pass can require a safe sideways leg before it gets closer
     // to the objective. If bounded A* cannot finish, let the column take one
     // known traversable step around the obstacle, then re-plan from there.
     private _travelled=_candidatePoint distance2D _from;
     if (_progress<=80 && {_travelled>=_step*.6} && {_goalDistance<=_startDistance+500}) then {
      private _score=_goalDistance+((_cost getOrDefault [_x,1e12])*.15);
      if (_score<_lateralScore) then {_lateralFrontier=_candidate;_lateralScore=_score;};
     };
   };
  };
 } forEach keys _closed;
  if (_frontier<0 && {_lateralFrontier>=0}) then {_frontier=_lateralFrontier;_goal=_frontier;diag_log format ["[WA BECTI TERRAIN] LATERAL_FRONTIER steps=%1 score=%2 from=%3 to=%4",_steps,round _lateralScore,_from,_to];};
  if (_frontier<0) then {_goal=_start;} else {if (_lateralFrontier<0 || {_bestProgress>80}) then {_goal=_frontier;diag_log format ["[WA BECTI TERRAIN] FRONTIER steps=%1 progress=%2 from=%3 to=%4",_steps,round _bestProgress,_from,_to];};};
};
if (!_complete && {_goal==_start}) exitWith {
 if (_resolution>125) then {diag_log format ["[WA BECTI TERRAIN] REFINE steps=%1 from=%2 to=%3",_steps,_from,_to];[_from,_to,_side,125] call NeroOP_fnc_bectiAITerrainRoute} else {diag_log format ["[WA BECTI TERRAIN] NO_SAFE_ROUTE resolution=%1 steps=%2 from=%3 to=%4",_resolution,_steps,_from,_to];[[],false]}
};
private _route=[];private _cursor=_goal;
while {_cursor>=0} do {_route pushBack ([ _cursor] call _point);_cursor=_parent getOrDefault [str _cursor,-1];};
reverse _route;
private _points=[];private _minimumSpacing=if (_complete) then {_step*.65} else {_step*.4};
{if (count _points==0 || {(_points#(count _points-1)) distance2D _x>=_minimumSpacing}) then {_points pushBack _x;};} forEach _route;
if (count _points==0) exitWith {[[],false]};
if (_complete) then {_points set [count _points-1,_to];};
private _routeLength=0;private _previous=_from;{_routeLength=_routeLength+(_previous distance2D _x);_previous=_x;} forEach _points;
if (_complete) then {diag_log format ["[WA BECTI TERRAIN] ROUTE steps=%1 points=%2 detour=%3 from=%4 to=%5",_steps,count _points,round (_routeLength-(_from distance2D _to)),_from,_to];};
[_points,_complete]
