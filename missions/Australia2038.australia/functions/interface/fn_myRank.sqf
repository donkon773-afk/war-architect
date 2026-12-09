/*
    A38_fnc_myRank — this player's rank from the server's public player list (client).
*/
private _uid = getPlayerUID player;
private _rows = (missionNamespace getVariable ["A38_PLAYERS_PUBLIC", []]) select { (_x select 0) == _uid };
if (count _rows > 0) then { (_rows select 0) select 2 } else { missionNamespace getVariable ["A38_MY_RANK", 0] }
