/*
    A38_fnc_evidenceTick — places evidence documents near a player who approaches an evidence sector (server).
    The document lies on safe ground within 300 m of the sector centre; studying it calls A38_fnc_evidenceFound.
*/
#include "..\..\a38_macros.hpp"

if (isNil "A38_EVIDENCE_OBJS") then { A38_EVIDENCE_OBJS = []; };
private _players = allPlayers select { alive _x && {!(_x isKindOf "HeadlessClient_F")} };
{
    _x params ["_sid", "_genuine", "_found"];
    private _index = _forEachIndex;
    if (!_found && {(A38_EVIDENCE_OBJS findIf { (_x select 0) == _index }) < 0}) then {
        private _j = A38_SECTORS findIf { (_x select S_ID) == _sid };
        if (_j >= 0) then {
            private _center = (A38_SECTORS select _j) select S_POS;
            if ((_players findIf { (_x distance2D _center) < 1500 }) >= 0) then {
                private _p = [_center, 20, 300, 2, 0, 0.4, 0, [], [_center, _center]] call BIS_fnc_findSafePos;
                private _obj = createVehicle ["Land_File1_F", [_p select 0, _p select 1, 0], [], 0, "CAN_COLLIDE"];
                _obj allowDamage false;
                [_obj, _index] remoteExec ["A38_fnc_evidenceAction", 0, _obj];
                A38_EVIDENCE_OBJS pushBack [_index, _obj];
                private _m = createMarker [format ["A38_evidence_%1", _index], _obj getPos [random 60, random 360]];
                _m setMarkerShape "ELLIPSE";
                _m setMarkerSize [80, 80];
                _m setMarkerBrush "Border";
                _m setMarkerColor "ColorYellow";
            };
        };
    };
} forEach (A38_STORY select ST_EVIDENCE);
