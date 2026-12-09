/* Runs once at game start: writes the effective values to the RPT so the patch can be confirmed without a mission. */
private _titan=configFile>>"CfgAmmo">>"M_Titan_AA";
private _ir=_titan>>"Components">>"SensorsManagerComponent">>"Components">>"IRSensorComponent";
private _loaded=count("(configName _x) select [0,14]=='ACW_Guidance_P'"configClasses(configFile>>"CfgPatches"));
private _launchers=count("getNumber(_x>>'ACWG_sensorsAdded')==1"configClasses(configFile>>"CfgVehicles"));
diag_log format["[ACWG] launchers given their own sensors=%1 | Patriot own radar=%2",_launchers,isClass(configFile>>"CfgVehicles">>"pook_MIM104_PAC3_Base">>"Components">>"SensorsManagerComponent">>"Components">>"ACWLauncherRadar")];
diag_log format["[ACWG] config check: patch groups loaded=%1 | Titan AA: airViewCoef=%2 groundObjCoef=%3 maxTrackableSpeed=%4 seekerH=%5 lockCone=%6 keepCone=%7 lockMaxSpeed=%8 | IR template airViewCoef=%9 | RocketPods lockDelay=%10 | Scalpel cmImmunity=%11",
 _loaded,getNumber(_ir>>"AirTarget">>"viewDistanceLimitCoef"),getNumber(_ir>>"GroundTarget">>"objectDistanceLimitCoef"),getNumber(_ir>>"maxTrackableSpeed"),getNumber(_ir>>"angleRangeHorizontal"),
 getNumber(_titan>>"missileLockCone"),getNumber(_titan>>"missileKeepLockedCone"),getNumber(_titan>>"missileLockMaxSpeed"),
 getNumber(configFile>>"SensorTemplateIR">>"AirTarget">>"viewDistanceLimitCoef"),getNumber(configFile>>"CfgWeapons">>"RocketPods">>"weaponLockDelay"),getNumber(configFile>>"CfgAmmo">>"M_Scalpel_AT">>"cmImmunity")];
