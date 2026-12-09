class CfgPatches
{
    class WarArchitect_MiG31K
    {
        requiredVersion = 2.18;
        requiredAddons[] = {"pook_SovAF", "TT_added_bombs", "TT_kh47m2", "NeroMissileProfiles", "cba_xeh"};
        units[] = {"WA_MiG31K_OPFOR"};
        weapons[] = {"WA_Kh47m2_Launcher"};
    };
};

class CfgMagazines
{
    class TT_PylonRack_1Rnd_kh47m2;

    // The TT magazine only accepts O_BOMB_PYLON. Add the MiG-31's centerline
    // hardpoint while keeping its original compatibility and model.
    class WA_PylonRack_1Rnd_kh47m2 : TT_PylonRack_1Rnd_kh47m2
    {
        scope = 2;
        displayName = "1x KH-47M2 (MiG-31K)";
        displayNameShort = "KH-47M2";
        hardpoints[] = {"O_BOMB_PYLON", "POOK_MIG25_CENTERLINE"};
        pylonWeapon = "WA_Kh47m2_Launcher";
    };
};

class CfgWeapons
{
    class TT_kh47m2_Launcher;

    class WA_Kh47m2_Launcher : TT_kh47m2_Launcher
    {
        scope = 2;
        displayName = "KH-47M2 Launcher (MiG-31K)";
        magazines[] = {"WA_PylonRack_1Rnd_kh47m2"};
    };
};

class CfgVehicles
{
    class pook_MIG31_OPFOR;

    class WA_MiG31K_OPFOR : pook_MIG31_OPFOR
    {
        scope = 2;
        scopeCurator = 2;
        scopeArsenal = 2;
        displayName = "MiG-31K (KH-47M2)";

    };
};
// Preserve the complete inherited sensor/pylon tree. The parent's Components
// originates several levels above MiG-31; a nested forward override erases it.
class CfgFunctions {class WA31 {class Loadout {file="WarArchitectMiG31K\functions";class initLoadout {};};};};
class Extended_InitPost_EventHandlers {class WA_MiG31K_OPFOR {class WarArchitectMiG31K_loadout {init="(_this select 0) call WA31_fnc_initLoadout;";};};};
