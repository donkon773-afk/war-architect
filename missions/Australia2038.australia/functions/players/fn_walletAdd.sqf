/*
    A38_fnc_walletAdd — adds (or, negative, takes) credits of a player and publishes the wallets (server).
    The balance never goes below zero. Purchases and field sites debit inside the buyer's own remote call,
    so that call may take from his own wallet. Nothing else reaches a wallet from a client.
    Params: 0: STRING uid, 1: NUMBER credits, 2: BOOL publish (default true)
    Returns: NUMBER new balance
*/
params ["_uid", "_credits", ["_publish", true]];
if (!isServer) exitWith { 0 };
if (isMultiplayer && {isRemoteExecuted} && {_credits >= 0 || {(allPlayers findIf { getPlayerUID _x == _uid && {owner _x == remoteExecutedOwner} }) < 0}}) exitWith { 0 };
[_uid] call A38_fnc_walletGet;
private _w = A38_WALLETS select (A38_WALLETS findIf { (_x select 0) == _uid });
_w set [1, ((_w select 1) + _credits) max 0];
if (_publish) then { [] call A38_fnc_walletPublish; };
_w select 1
