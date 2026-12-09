from pathlib import Path
r=Path('missions/Australia_CivilWar_2035_Host.australia/acw')
p=r/'fn_accept.sqf';s=p.read_text('utf-8');mark='ACW_serial = (missionNamespace';at=s.index(mark);s=s[:at]+'''private _urbanPositions=[];
if(_required=="NIGHT")then{
 private _houses=(nearestObjects[_pos,["House"],1000])select{count(_x buildingPos -1)>=2};
 if(count _houses>0)then{_urbanPositions=(selectRandom _houses)buildingPos -1;_pos=+(_urbanPositions select 0);};
};
if(_required=="NIGHT" && {count _urbanPositions<2})exitWith{hint "В этом районе нет подходящего здания. Выберите операцию повторно.";false};
'''+s[at:];s=s.replace('private _spawnFailed =','''if(_required=="NIGHT")then{
 {if(!isNull _x)then{_x setPosATL(_urbanPositions select(_forEachIndex mod count _urbanPositions));};}forEach(_payload+_targets);
};
private _spawnFailed =''');p.write_text(s,'utf-8')
p=r/'war/fn_airNetwork.sqf';s=p.read_text('utf-8').replace('_side reportRemoteTarget[_target,6];','_side reportRemoteTarget[_target,6];_target confirmSensorTarget[_side,true];');p.write_text(s,'utf-8')
# Add dedicated hidden regression phase; production mission contains no test hooks.
p=Path('tools/run-acw-host-qa.js');s=p.read_text('utf-8').replace("'cruise', 'samlogistics'].includes(result.phase)","'cruise', 'samlogistics', 'repair'].includes(result.phase)");s=s.replace("if (phase === 'integration') suites.push", "if (phase === 'repair') suites.push('acw-repair-qa.sqf');\n  if (phase === 'integration') suites.push");s=s.replace("const required = phase === 'cruise'", "const required = phase === 'repair' ? [...STARTUP_CHECKS,'HOST_REPAIR_FINISHED',...['SAVE_WINDOW','NIGHT_DAY_REJECT','NIGHT_ACCEPT','NIGHT_URBAN','NIGHT_DAWN_FAIL','CONVOY_BOTH_SIDES','CONVOY_DELIVERY','CONVOY_DESTROYED','BRIDGE_CONNECTED','BRIDGE_EXECUTED','BRIDGE_ACK','AA_MOBILE_BOTH'].map(n=>'REPAIR_'+n)] : phase === 'cruise'");s=s.replace("['PROFILE_FOUND','BAD_SAVE_REJECTED'","['OTHER_FACTIONS_ACCEPTED','FACTIONS_RESTORED','PROFILE_FOUND','BAD_SAVE_REJECTED'");p.write_text(s,'utf-8')
p=Path('tests/acw-host-qa.sqf');s=p.read_text('utf-8').replace('if(_phase=="frontload")exitWith{','''if(_phase=="repair")exitWith{
 []execVM "acw-repair-qa.sqf";
 _deadline=diag_tickTime+240;
 waitUntil{uiSleep 0.2;diag_tickTime>_deadline || {missionNamespace getVariable["ACW_repairQADone",false]}};
 ["HOST_REPAIR_FINISHED",missionNamespace getVariable["ACW_repairQADone",false]]call _assert;
 call _finish;
};
if(_phase=="frontload")exitWith{''');p.write_text(s,'utf-8')
p=Path('tools/verify-acw-host.js');s=p.read_text('utf-8').replace("const tests = fs.readdirSync", "parse(['--input-sqf',path.join(ROOT,'addons/ACWBlackFoxBridge/fn_postInit.sqf'),'--input-sqf',path.join(ROOT,'addons/ACWBlackFoxBridge/runtime.sqf')], 'bridge-sqf');\nconst tests = fs.readdirSync");p.write_text(s,'utf-8')
