/* Can this aircraft class carry an anti-radiation missile on at least one pylon?
   The hardpoints that accept such missiles are collected once from the loaded pylon magazines. */
params["_class"];
if(isNil "ACW_armHardpoints")then{
 ACW_armHardpoints=[];
 {
  if(([getText(_x>>"ammo")]call ACW_fnc_ammoKind)=="arm")then{
   {ACW_armHardpoints pushBackUnique toLower _x;}forEach getArray(_x>>"hardpoints");
  };
 }forEach("getText(_x>>'pylonWeapon')!=''"configClasses(configFile>>"CfgMagazines"));
 diag_log format["[ACW][AIR] hardpoints that take anti-radiation missiles: %1",count ACW_armHardpoints];
};
if(count ACW_armHardpoints==0)exitWith{false};
(("true"configClasses(configFile>>"CfgVehicles">>_class>>"Components">>"TransportPylonsComponent">>"Pylons"))findIf{
 (getArray(_x>>"hardpoints")findIf{toLower _x in ACW_armHardpoints})>=0
})>=0
