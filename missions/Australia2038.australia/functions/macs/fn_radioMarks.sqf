/*
    A38_fnc_radioMarks — headquarters marked the enemy it knows about on this player's map (client).
    Local markers, gone after three minutes.
    Params: 0 ARRAY [[kind, [x, y], distance, direction], ...] (A38_fnc_knownEnemies)
*/
params [["_marks", []]];
if (!hasInterface) exitWith {};
if (_marks isEqualTo []) exitWith { ["Штаб: о противнике рядом с вами данных нет.", false] call A38_fnc_playerMessage; };
private _stamp = [daytime, "HH:MM"] call BIS_fnc_timeToString;
private _names = [];
{
    _x params ["_kind", "_pos"];
    private _m = createMarkerLocal [format ["a38_hq_%1_%2", round (time * 10), _forEachIndex], _pos];
    _m setMarkerTypeLocal "hd_warning";
    _m setMarkerColorLocal "ColorOPFOR";
    _m setMarkerTextLocal format ["%1 (%2)", _kind, _stamp];
    _names pushBack _m;
} forEach _marks;
[format ["Штаб: на карте отмечено позиций противника — %1, отметки держатся 3 минуты.", count _marks], false] call A38_fnc_playerMessage;
_names spawn { sleep 180; { deleteMarkerLocal _x; } forEach _this; };
