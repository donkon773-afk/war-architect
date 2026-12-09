/*
    A38_fnc_walletPublish — broadcasts [uid, credits] of every wallet, rounded (server).
*/
if (!isServer) exitWith {};
if (isNil "A38_WALLETS") then { A38_WALLETS = []; };
A38_WALLET_PUBLIC = A38_WALLETS apply { [_x select 0, round (_x select 1)] };
publicVariable "A38_WALLET_PUBLIC";
