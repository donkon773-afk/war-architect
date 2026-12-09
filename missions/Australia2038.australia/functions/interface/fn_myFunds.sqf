/*
    A38_fnc_myFunds — this player's credits from the public wallet list (client).
*/
private _uid = getPlayerUID player;
if (_uid == "") then { _uid = "_SP_PLAYER_"; };
private _rows = (missionNamespace getVariable ["A38_WALLET_PUBLIC", []]) select { (_x select 0) == _uid };
if (count _rows > 0) then { (_rows select 0) select 1 } else { missionNamespace getVariable ["A38_START_FUNDS", 1500] }
