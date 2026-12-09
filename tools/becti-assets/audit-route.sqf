/* Replays Takistan routes that repeatedly failed in the player's RPT. */
if (!isServer || {!canSuspend}) exitWith {};
private _cases=[
 ["East mountain approach",east,[8222.93,2032.84,0.00143433],[7096.82,5324.02]],
 ["West mountain approach",west,[5942.66,11541.6,0.00144196],[6574.76,9488.05]]
];
{
 _x params ["_name","_side","_from","_to"];
 private _started=diag_tickTime;
 private _result=[_from,_to,_side] call NeroOP_fnc_bectiAIRoad;
 private _points=_result param [0,[]];private _complete=_result param [1,false];
 // A waypoint over water is valid when it is on a large road bridge. The
 // route planner explicitly admits getRoadInfo isBridge segments, so do not
 // make the audit reject those same legal crossings.
 private _water=_points findIf {surfaceIsWater _x && {(_x nearRoads 18) findIf {private _info=getRoadInfo _x;count _info>8 && {_info param [8,false]}}<0}};
 private _valid=count _points>0 && {_water<0} && {_points findIf {(_x#0)<0 || {(_x#1)<0} || {(_x#0)>worldSize} || {(_x#1)>worldSize}}<0};
 ["known RPT route returns safe points "+_name,_valid,["complete",_complete,"points",count _points,"waterIndex",_water,"seconds",diag_tickTime-_started,"from",_from,"to",_to]] call WA_QA_check;
 diag_log format ["[WA QA ROUTE] name=%1 complete=%2 points=%3 waterIndex=%4 seconds=%5 from=%6 to=%7",_name,_complete,count _points,_water,diag_tickTime-_started,_from,_to];
} forEach _cases;
