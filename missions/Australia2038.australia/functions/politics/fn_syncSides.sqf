/*
    A38_fnc_syncSides — engine side relations from the political relation matrix.
    Hostile (<0) sides are enemies; neutral and allied sides do not shoot each other.
*/
#include "..\..\a38_macros.hpp"
private _rels = A38_POLITICS select P_RELATIONS;
private _engine = [west, east, independent];
for "_a" from 0 to 2 do {
    for "_b" from 0 to 2 do {
        if (_a != _b) then { (_engine select _a) setFriend [_engine select _b, [0, 1] select (REL(_rels, _a, _b) >= 0)]; };
    };
    civilian setFriend [_engine select _a, 1];
    (_engine select _a) setFriend [civilian, 1];
};
["SIDES", ["relations %1", _rels]] call A38_fnc_log;
