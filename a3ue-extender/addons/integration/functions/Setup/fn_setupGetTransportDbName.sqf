/* Return a session-bound DB name or empty string. Never guess a shared DB. */
private _sessionId = missionNamespace getVariable ["WA_A3UE_setupPackageSessionId", ""];
if !(_sessionId isEqualType "" && {count _sessionId == 32}) exitWith {""};
private _invalidByte = (toArray (toLower _sessionId)) findIf {
    !((_x >= 48 && {_x <= 57}) || {_x >= 97 && {_x <= 102}})
};
if (_invalidByte >= 0) exitWith {""};
format ["WA_A3UE_setup_%1", toLower _sessionId]
