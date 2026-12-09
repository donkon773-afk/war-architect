/*
    A38_fnc_walletGet — credits of a player (server). A new player starts with A38_START_FUNDS.
    Params: 0: STRING uid ("_SP_PLAYER_" in singleplayer)
    Returns: NUMBER credits
*/
params ["_uid"];
if (isNil "A38_WALLETS") then { A38_WALLETS = []; };
private _i = A38_WALLETS findIf { (_x select 0) == _uid };
if (_i < 0) then { _i = A38_WALLETS pushBack [_uid, missionNamespace getVariable ["A38_START_FUNDS", 1500]]; };
(A38_WALLETS select _i) select 1
