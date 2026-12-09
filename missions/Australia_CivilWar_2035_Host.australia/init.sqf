/* Australia adaptation of Bidass' GPL Dynamic Civil War. See CREDITS_RU.md. */
if(isServer && {hasInterface})then{
 waitUntil{sleep 0.1;!isNull player};
 group player selectLeader player;
 // The original setup scene is live: aircraft/vehicle changes can cause explosions
 // before the player can close the faction and arsenal screens.
 ACW_setupProtectedUnits=(units group player)apply{private _entry=[_x,isDamageAllowed _x];_x allowDamage false;_entry};
};
[] execVM "DCW\init.sqf";
[] spawn ACW_fnc_init;
