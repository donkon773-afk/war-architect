/*
    Validate that a fire proposal is tied to the exact V3 contact rows retained
    for its queued request. V3 preserves perceived Position3D, error radius and
    frame without converting them. This producer sets frame UNKNOWN, and no
    trusted no-fire/safety provider exists, so fire planning always fails closed.
    Caller-supplied fire snapshots and weapon policy are not authority here.

    Params:
      0 typed intent envelope
      1 trusted AI context copied from the accepted-intent ledger
      2 ignored compatibility slot for a future provider-owned snapshot
      3 ignored compatibility slot for server-owned weapon policy

    Returns: [allAccepted, reasonCode, rows]. No planner or A3U API is called.
*/
params [
	["_intent", [], [[]]],
	["_aiContext", createHashMap, [createHashMap]],
	["_fireSnapshot", createHashMap, [createHashMap]],
	["_weaponPolicy", createHashMap, [createHashMap]]
];

private _deny = {
	params ["_reason"];
	[false, _reason, []]
};

if (isNil "A3UE_fnc_aiValidateIntent") exitWith {
	["DEPENDENCY_FUNCTION_UNAVAILABLE"] call _deny
};

private _validation = [_intent, _aiContext] call A3UE_fnc_aiValidateIntent;
if !(_validation isEqualType [] && {count _validation == 3} && {_validation # 0}) exitWith {
	[false, if (_validation isEqualType [] && {count _validation > 1}) then {_validation # 1} else {"AI_VALIDATION_FAILED"}, []]
};
private _sanitized = _validation # 2;
if !(_sanitized isEqualType [] && {count _sanitized == 12}) exitWith {["SANITIZED_ENVELOPE_INVALID"] call _deny};
_sanitized params ["_magic", "_version", "_requestId", "_missionEpoch", "_commandEpoch", "_sideName", "_tier", "_revision", "_snapshotAt", "_expiresAt", "_actions", "_summary"];

private _fireActions = _actions select {(_x # 0) in ["ARTILLERY_REQUEST", "CRUISE_MISSILE_REQUEST", "BALLISTIC_MISSILE_REQUEST", "SAM_INTERCEPT_REQUEST"]};
if (_fireActions isEqualTo []) exitWith {[true, "NO_FIRE_PROPOSALS", []]};

private _evidenceRequestId = if (isNil {_aiContext get "requestBoundContactEvidenceRequestId"}) then {""} else {_aiContext get "requestBoundContactEvidenceRequestId"};
if !(_evidenceRequestId isEqualType "" && {_evidenceRequestId isEqualTo _requestId}) exitWith {
	["REQUEST_BOUND_CONTACT_EVIDENCE_REQUEST_MISMATCH"] call _deny
};
private _evidence = if (isNil {_aiContext get "requestBoundContactEvidence"}) then {[]} else {_aiContext get "requestBoundContactEvidence"};
private _knownTargets = if (isNil {_aiContext get "knownTargets"}) then {[]} else {_aiContext get "knownTargets"};
if !(_evidence isEqualType [] && {_knownTargets isEqualType []} && {count _evidence <= 32} && {count _knownTargets <= 32} && {count _evidence == count _knownTargets} && {_evidence isNotEqualTo []}) exitWith {
	["REQUEST_BOUND_CONTACT_EVIDENCE_MISSING"] call _deny
};

private _evidenceIds = [];
private _evidenceError = "";
{
    if !(_x isEqualType [] && {count _x == 9}) exitWith {_evidenceError = "REQUEST_BOUND_CONTACT_ROW_INVALID"};
	_x params ["_contactId", "_className", "_contactSide", "_position3D", "_positionErrorMeters", "_positionFrame", "_ageAtSnapshot", "_receivedAt", "_sourceGroup"];
	if !(
		_contactId isEqualType "" && {_contactId != ""} && {!(_contactId in _evidenceIds)} &&
		{_className isEqualType ""} && {_className regexMatch "^[A-Za-z0-9_]{1,64}$"} &&
		{_contactSide isEqualType ""} && {_contactSide in ["WEST", "EAST", "INDEPENDENT", "CIVILIAN"]} &&
		{_position3D isEqualType []} && {count _position3D == 3} && {_position3D findIf {!(_x isEqualType 0) || {!finite _x}} < 0} &&
		{(_position3D#0) >= 0} && {(_position3D#0) <= worldSize} && {(_position3D#1) >= 0} && {(_position3D#1) <= worldSize} && {abs (_position3D#2) <= 100000} &&
		{_positionErrorMeters isEqualType 0} && {finite _positionErrorMeters} && {_positionErrorMeters >= 0} && {_positionErrorMeters <= 100000} &&
		{_positionFrame isEqualType ""} && {count _positionFrame <= 16} &&
		{_ageAtSnapshot isEqualType 0} && {finite _ageAtSnapshot} && {_ageAtSnapshot >= 0} && {_ageAtSnapshot <= 15} &&
		{_receivedAt isEqualType 0} && {finite _receivedAt} && {_receivedAt >= 0} &&
		{_sourceGroup isEqualType ""} && {count _sourceGroup <= 48} && {_sourceGroup find "|" < 0}
	) exitWith {_evidenceError = "REQUEST_BOUND_CONTACT_ROW_INVALID"};
	if !(_contactId in (_knownTargets apply {_x param [1, ""]})) exitWith {_evidenceError = "REQUEST_BOUND_CONTACT_TARGET_MISMATCH"};
	private _knownIndex = _knownTargets findIf {_x isEqualType [] && {count _x == 11} && {(_x#1) isEqualTo _contactId}};
	if (_knownIndex < 0) exitWith {_evidenceError = "REQUEST_BOUND_CONTACT_TARGET_MISMATCH"};
	private _known = _knownTargets#_knownIndex;
	if !(
		(_known#0) isEqualTo "WA_A3UE_CONTACT_V3" && {(_known#2) isEqualTo _contactSide} &&
		{(_known#3) isEqualTo _className} && {(_known#4) isEqualTo _position3D} &&
		{(_known#5) isEqualTo _positionErrorMeters} && {(_known#6) isEqualTo _positionFrame} &&
		{(_known#7) isEqualType 0} && {finite (_known#7)} && {abs ((_known#7) - _ageAtSnapshot) <= 0.001}
	) exitWith {
		_evidenceError = "REQUEST_BOUND_CONTACT_TARGET_MISMATCH"
	};
	_evidenceIds pushBack _contactId;
} forEach _evidence;
if (_evidenceError != "") exitWith {[_evidenceError] call _deny};
private _knownIds = _knownTargets apply {_x param [1, ""]};
if ((_evidenceIds isNotEqualTo _knownIds) || {(_fireActions findIf {!((_x#1) in _evidenceIds)}) >= 0}) exitWith {
	["REQUEST_BOUND_CONTACT_TARGET_MISMATCH"] call _deny
};

/* Binding is proven, but UNKNOWN frame and missing trusted fire-safety evidence
   prohibit planning. The error radius is uncertainty in meters, never a
   probability/confidence score. Caller-supplied target records/no-fire flags
   cannot fill this server-owned evidence gap. */
private _rows = _fireActions apply {
	private _fireAction = _x;
	private _contactIndex = _evidence findIf {(_x#0) isEqualTo (_fireAction#1)};
	private _positionFrame = if (_contactIndex < 0) then {"UNKNOWN"} else {(_evidence#_contactIndex)#5};
	[
		_fireAction#0,
		_fireAction#1,
		false,
		"TARGET_POSITION_FRAME_UNVERIFIED",
		createHashMapFromArray [
			["requestId", _requestId],
			["targetId", _fireAction#1],
			["sourceSchema", "WA_A3UE_CONTACT_V3"],
			["availablePosition", "Position3D"],
			["positionFrame", _positionFrame],
			["positionErrorMeters", "PRESERVED_NOT_PROBABILITY"],
			["requiredPosition", "ASL"],
			["confidence", "NOT_DERIVED"],
			["fireSafetyData", "UNAVAILABLE"]
		],
		createHashMapFromArray [["mode", "DRY_RUN"], ["wouldFire", false]]
	]
};
[false, "TARGET_POSITION_FRAME_UNVERIFIED", _rows]
