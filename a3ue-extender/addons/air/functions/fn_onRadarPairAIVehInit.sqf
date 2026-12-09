/*
    AIVehInit is fired locally during A3A_fnc_AIVEHinit. Radar/SAM creation
    applies radar settings and A3A_samMarker immediately after that call, so
    this callback only requests a later owner-local reconciliation.
*/
if !(isServer || {!hasInterface}) exitWith {[false, "NOT_SERVER_OR_HC"]};
if !(_this isEqualType [] && {count _this == 2}) exitWith {[false, "INVALID_EVENT_PAYLOAD"]};

private _vehicle = _this select 0;
private _eventSide = _this select 1;
if !(_vehicle isEqualType objNull && {_eventSide isEqualType sideUnknown}) exitWith {[false, "INVALID_EVENT_TYPES"]};
if (isNull _vehicle) exitWith {[false, "NULL_VEHICLE"]};
if !(local _vehicle) exitWith {[false, "NOT_LOCAL"]};

private _ownerSide = _vehicle getVariable ["ownerSide", sideUnknown];
if !(_ownerSide isEqualType sideUnknown && {_ownerSide isEqualTo _eventSide}) exitWith {[false, "SIDE_MISMATCH"]};

private _occupantsSide = missionNamespace getVariable ["Occupants", west];
private _invadersSide = missionNamespace getVariable ["Invaders", east];
private _faction = switch (_eventSide) do {
	case _occupantsSide: {missionNamespace getVariable ["A3A_faction_occ", createHashMap]};
	case _invadersSide: {missionNamespace getVariable ["A3A_faction_inv", createHashMap]};
	default {createHashMap};
};
if !(_faction isEqualType createHashMap) exitWith {[false, "FACTION_TEMPLATE_UNAVAILABLE"]};

private _radar = [(_faction getOrDefault ["vehicleRadar", ""])] call WA_A3UE_Air_fnc_getRadarTemplateClasses;
private _sam = [(_faction getOrDefault ["vehicleSam", ""])] call WA_A3UE_Air_fnc_getRadarTemplateClasses;
if !((_radar select 0) && {_sam select 0}) exitWith {[false, "FACTION_TEMPLATE_INVALID"]};
private _class = typeOf _vehicle;
if !(_class in (_radar select 1) || {_class in (_sam select 1)}) exitWith {[false, "NOT_TEMPLATE_RADAR_OR_SAM"]};

private _id = netId _vehicle;
if !(_id isEqualType "" && {_id isNotEqualTo ""} && {_id isNotEqualTo "0:0"}) exitWith {[false, "NET_ID_UNAVAILABLE"]};
private _candidates = missionNamespace getVariable ["WA_A3UE_Air_RadarPairCandidates", createHashMap];
if !(_candidates isEqualType createHashMap) exitWith {[false, "CANDIDATE_CACHE_INVALID"]};
if (!(_id in _candidates) && {count _candidates >= 512}) exitWith {[false, "CANDIDATE_CACHE_LIMIT"]};
// Candidates are provisional because A3U assigns A3A_samMarker after this
// event. A bounded lifetime prevents unmatched objects from occupying the
// cache forever if location setup or template resolution fails.
_candidates set [_id, [_vehicle, _eventSide, _class, owner _vehicle, diag_tickTime]];
missionNamespace setVariable ["WA_A3UE_Air_RadarPairCandidates", _candidates];
[true, "TEMPLATE_VEHICLE_CACHED"]
