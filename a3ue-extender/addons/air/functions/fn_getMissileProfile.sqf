/*
    Return a candidate data row from profiles\missiles.json.
    The JSON file is review/build input only; Arma does not load it here.
    A generated CfgNeroMissileProfiles mapping is deliberately not provided yet.

    Params:
        0: STRING profile id
    Returns:
        ARRAY [BOOL found, STRING reason, ARRAY profile]
*/
params [["_profileId", "", [""]]];

if (_profileId isEqualTo "") exitWith {[false, "invalid-profile-id", []]};
[false, "profile-data-not-loaded", []]
