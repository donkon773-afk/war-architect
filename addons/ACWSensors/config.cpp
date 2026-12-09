class CfgPatches {class ACW_Sensors {requiredVersion=2.18;requiredAddons[]={"A3_Data_F_Sams_Loadorder"};units[]={};weapons[]={};};};
// Preserve each missile's seeker type and countermeasures. Correct the common data-link
// marking gate and long-range ground radar envelope; do not fabricate IR/laser contacts.
class SensorTemplatePassiveRadar;
class SensorTemplateDataLink:SensorTemplatePassiveRadar {allowsMarking=1;};
class CfgVehicles {
 class StaticMGWeapon;
 class Radar_System_01_base_F:StaticMGWeapon {
  class Components;
 };
 class Radar_System_02_base_F:StaticMGWeapon {
  class Components;
 };
 class B_Radar_System_01_F:Radar_System_01_base_F {
  class Components:Components {class SensorsManagerComponent {class Components {
   class ActiveRadarSensorComponent {
    componentType="ActiveRadarSensorComponent";allowsMarking=1;angleRangeHorizontal=360;angleRangeVertical=100;typeRecognitionDistance=24000;
    maxTrackableSpeed=2000;minTrackableSpeed=-2000;minTrackableATL=5;maxTrackableATL=24000;groundNoiseDistanceCoef=0.1;maxGroundNoiseDistance=20;
    class AirTarget {minRange=24000;maxRange=32000;objectDistanceLimitCoef=-1;viewDistanceLimitCoef=-1;};
    class GroundTarget {minRange=0;maxRange=0;};
   };
  };};};
 };
 class O_Radar_System_02_F:Radar_System_02_base_F {
  class Components:Components {class SensorsManagerComponent {class Components {
   class ActiveRadarSensorComponent {
    componentType="ActiveRadarSensorComponent";allowsMarking=1;angleRangeHorizontal=360;angleRangeVertical=100;typeRecognitionDistance=24000;
    maxTrackableSpeed=2000;minTrackableSpeed=-2000;minTrackableATL=5;maxTrackableATL=24000;groundNoiseDistanceCoef=0.1;maxGroundNoiseDistance=20;
    class AirTarget {minRange=24000;maxRange=32000;objectDistanceLimitCoef=-1;viewDistanceLimitCoef=-1;};
    class GroundTarget {minRange=0;maxRange=0;};
   };
  };};};
 };
};

