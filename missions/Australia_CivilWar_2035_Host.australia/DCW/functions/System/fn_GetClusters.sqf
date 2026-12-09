/*
  Original Dynamic Civil War by Bidass, GNU GPL.
  Australia adaptation: enumerate enterable buildings once per broad terrain tile,
  deduplicate them, then form bounded native DCW compound records. This covers the
  entire terrain, including isolated farms, without the original quadratic overlap
  pass and without repeating the same building in several population pools.
*/
params ["_gameArea"];
private _scanStep = 2400;
private _scanRadius = 1750;
private _cellSize = (MAX_CLUSTER_SIZE * 2) max 400 min 800;
private _seen = createHashMap;
private _cells = createHashMap;
private _tiles = 0;
private _start = diag_tickTime;
for "_cx" from (_scanStep / 2) to (worldSize + _scanStep / 2) step _scanStep do {
    for "_cy" from (_scanStep / 2) to (worldSize + _scanStep / 2) step _scanStep do {
        private _houses = [[_cx,_cy,0],_scanRadius] call DCW_fnc_findBuildings;
        {
            private _building = _x;
            private _id = str _building;
            if !(_seen getOrDefault [_id,false]) then {
                _seen set [_id,true];
                private _pos = getPosATL _building;
                if (_pos inArea _gameArea && {!surfaceIsWater _pos}) then {
                    private _key = format ["%1_%2",floor((_pos select 0)/_cellSize),floor((_pos select 1)/_cellSize)];
                    private _members = _cells getOrDefault [_key,[]];
                    _members pushBack _building;
                    _cells set [_key,_members];
                };
            };
        } forEach _houses;
        _tiles = _tiles + 1;
        if (_tiles mod 4 == 0) then { sleep 0.01; };
    };
};
private _clusters = [];
{
    private _buildings = _cells get _x;
    private _count = count _buildings;
    if (_count > 0) then {
        private _pos = [0,0,0];
        { private _bp = getPosATL _x; _pos set [0,(_pos select 0)+(_bp select 0)]; _pos set [1,(_pos select 1)+(_bp select 1)]; } forEach _buildings;
        _pos = [(_pos select 0)/_count,(_pos select 1)/_count,0];
        private _radius = 60;
        { _radius = _radius max ((_x distance2D _pos)+25); } forEach _buildings;
        private _military = ({ getText(configFile >> "CfgVehicles" >> typeOf _x >> "vehicleClass") in ["Structures_Military","Structures_Airport","Fortifications"] } count _buildings) > (_count/6);
        private _locations = nearestLocations [_pos,["NameCityCapital","NameCity","NameVillage","NameLocal","Airport"],1200];
        private _named = count _locations > 0;
        private _name = if (_named) then { text (_locations select 0) } else { localize "STR_DCW_getclusters_compound" };
        if (_name == "") then { _name = "Поселение"; };
        _clusters pushBack [_pos,_radius,_count,_named,_name,_military,_buildings,"ACW_"+_x];
    };
} forEach keys _cells;
diag_log format ["[ACW] DCW terrain scan: %1 tiles, %2 unique houses, %3 compounds, %4 seconds",_tiles,count _seen,count _clusters,diag_tickTime-_start];
_clusters;
