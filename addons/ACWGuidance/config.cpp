class CfgPatches {
 class ACW_Guidance_Core {
  name="ACW Guidance";author="Architect War";
  requiredVersion=2.18;
  requiredAddons[]={"A3_Data_F_Sams_Loadorder","A3_Functions_F"};
  units[]={};weapons[]={};
 };
};

// Lock range of infra-red and optical sensors must not depend on the graphics view distance.
// (Radar, laser and data-link templates already ignore it.) Vehicles and missiles that inherit
// these templates without redefining the ranges get the fix from here; missiles that redefine
// them are covered one by one in acw_guidance_patches.pbo.
class SensorTemplateAntiRadiation;
class SensorTemplateIR: SensorTemplateAntiRadiation {
 class AirTarget {minRange=500;maxRange=3000;objectDistanceLimitCoef=-1;viewDistanceLimitCoef=-1;};
 class GroundTarget {minRange=500;maxRange=2000;objectDistanceLimitCoef=-1;viewDistanceLimitCoef=-1;};
};

class CfgFunctions {
 class ACWG {
  tag="ACWG";
  class Main {
   file="acw_guidance";
   class init {postInit=1;};
   class selfcheck {preStart=1;};
  };
 };
};
