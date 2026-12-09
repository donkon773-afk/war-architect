class CfgVehicles {
 class Man {scope=0;};
 class CAManBase: Man {simulation="soldier";scope=1;};
 class TEST_Rifleman: CAManBase {scope=2;faction="TEST_FACTION";displayName="Rifleman";};
 class pook_PUAZO_spawnerOPFOR: CAManBase {scope=2;faction="TEST_FACTION";displayName="Spawn gun battery";};
};
class CfgWeapons {
 class TEST_PublicRifle {scope=2;};
 class TEST_PrivateLauncher {scope=0;};
};
