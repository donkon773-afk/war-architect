/*
    A38_fnc_supportPoint — where a report or a request points (server).

    Tried in order: a grid in the text, as in A38_fnc_sofRadioResolve, within 25 km; a sector name by its stem;
    "ко мне", "к нам", "сюда"; the explicit point; the player's remembered look, not older than 30 s on the
    tablet or 180 s on the radio and within 3 km. Coordinates of a client are checked, never trusted.
    Words that try to give a grid and fail stop here with BAD_GRID: a mistyped grid must not become the look.
    The field of the tablet holds nothing but a grid, so whatever it holds and cannot be read does the same.

    Params: 0 OBJECT player, 1 STRING text, 2 ARRAY point, 3 STRING via "TABLET" or "RADIO"
    Returns: [pos, source], source GRID, SECTOR, SELF, MAP, LOOK, NONE or BAD_GRID, pos [] for the last two
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};
params [["_unit", objNull, [objNull]], ["_text", "", [""]], ["_point", [], [[]]], ["_via", "TABLET", [""]]];
forceUnicode 1;
private _lower = toLower _text;

private _land = {
    params ["_p"];
    if !(_p isEqualType []) exitWith { [] };
    if (count _p < 2) exitWith { [] };
    _p params ["_px", "_py"];
    if !(_px isEqualType 0 && {_py isEqualType 0}) exitWith { [] };
    if !(finite _px && {finite _py}) exitWith { [] };
    if (_px < 0 || {_py < 0} || {_px > worldSize} || {_py > worldSize} || {surfaceIsWater [_px, _py]}) exitWith { [] };
    [_px, _py, 0]
};

private _grid = [];
private _grids = _lower regexFind ["(?:^|[^0-9])([0-9]{3})[ ,:;/-]*([0-9]{3})(?![0-9])/g"];
if (count _grids > 0) then {
    private _g = _grids select 0;
    private _gx = (_g select 1) select 0;
    private _gy = (_g select 2) select 0;
    private _spot = [[100 * parseNumber _gx + 50, 100 * parseNumber _gy + 50, 0]] call _land;
    if (count _spot == 3 && {mapGridPosition _spot == (_gx + _gy)} && {_spot distance2D _unit <= 25000}) then { _grid = _spot; };
};
if (count _grid == 3) exitWith { [_grid, "GRID"] };

// Five digits and more stand for a grid, with the separators a grid may have. Fewer are a count or a distance.
private _digits = 0;
private _run = 0;
{
    if (_x >= 48 && {_x <= 57}) then {
        _run = _run + 1;
        _digits = _digits max _run;
    } else {
        if !(_x in [32, 44, 45, 47, 58, 59]) then { _run = 0; };
    };
} forEach (toArray _lower);
if (count _grids > 0 || {_digits >= 5} || {(_lower find "квадрат") >= 0} || {(_lower find "координат") >= 0}) exitWith { [[], "BAD_GRID"] };

private _words = _lower splitString " ,.!?:;()/-";
private _sid = "";
{
    _x params ["_stem", "_id"];
    if ((_words findIf { (_x find _stem) == 0 }) >= 0) exitWith { _sid = _id; };
} forEach [
    ["перт", "W_PERTH"], ["леонор", "W_LEONORA"], ["налл", "W_NULLARBOR"], ["налар", "W_NULLARBOR"], ["уиллар", "NW_WILLARE"],
    ["дарвин", "N_DARWIN"], ["алис", "C_ALICE"], ["пайн", "C_PINEGAP"], ["кубер", "C_COOBER"],
    ["линкольн", "S_PORTLINCOLN"], ["аделаид", "S_ADELAIDE"], ["тейлем", "S_TAILEM"], ["милдьюр", "SE_MILDURA"],
    ["мельбурн", "SE_MELBOURNE"], ["брокен", "E_BROKENHILL"], ["батерст", "E_BATHURST"], ["сидне", "E_SYDNEY"],
    ["тувумб", "NE_TOOWOOMBA"], ["брисбен", "NE_BRISBANE"], ["маунт", "NE_MOUNTISA"], ["кэрнс", "NE_CAIRNS"],
    ["хобарт", "T_HOBART"]
];
private _j = A38_SECTORS findIf { (_x select S_ID) == _sid };
if (_j >= 0) exitWith { [+((A38_SECTORS select _j) select S_POS), "SECTOR"] };

private _normal = _words joinString " ";
if (["ко мне", "к нам", "сюда"] findIf { (_normal find _x) >= 0 } >= 0) exitWith {
    private _self = getPosATL _unit;
    [[_self select 0, _self select 1, 0], "SELF"]
};
if (_via == "TABLET" && {count _words > 0}) exitWith { [[], "BAD_GRID"] };

private _spot = [_point] call _land;
if (count _spot == 3) exitWith { [_spot, "MAP"] };

private _look = _unit getVariable ["A38_supLook", []];
if (count _look == 4) then {
    _spot = [_look select 0] call _land;
    if (count _spot != 3 || {diag_tickTime - (_look select 3) > ([30, 180] select (_via == "RADIO"))} || {_spot distance2D _unit > 3000}) then { _spot = []; };
};
if (count _spot == 3) exitWith { [_spot, "LOOK"] };
[[], "NONE"]
