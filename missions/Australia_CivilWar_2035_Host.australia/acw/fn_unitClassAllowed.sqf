/* A public infantry class must not be an editor helper that spawns a battery,
   module or vehicle from its Init event. Those helpers remain available in Zeus. */
params [["_class","",[""]]];
private _cfg=configFile>>"CfgVehicles">>_class;
if(!isClass _cfg || {!(_class isKindOf "CAManBase")})exitWith{false};
private _name=toLower _class;
if((_name find "spawner")>=0 || {(_name find "_virtual")>=0})exitWith{false};
getText(_cfg>>"simulation")=="soldier"
