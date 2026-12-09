class CfgPatches {class blackfox_bridge {units[]={};weapons[]={};requiredVersion=2.18;requiredAddons[]={"A3_Functions_F"};name="BlackFox ACW Bridge 2";};};
class CfgFunctions {class BF {tag="BF";class Bridge {file="blackfox_bridge";class postInit {postInit=1;};};};};
