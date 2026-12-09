/* Hidden QA copy only. Never creates replacement playable slots or forces an SP mission into MP. */
disableSerialization;
params [["_phase","smoke",[""]]];
ACW_hostQAResults = [];
private _assert = {
 params ["_name","_ok",["_details",""]];
 ACW_hostQAResults pushBack [_name,_ok,_details];
 diag_log format ["[ACW][QA] %1 %2 %3",["FAIL","PASS"] select _ok,_name,_details];
};
private _finish = {
 ACW_hostQADone = true;
 diag_log format ["[ACW][QA] DONE host checks=%1 failed=%2",count ACW_hostQAResults,{!(_x select 1)} count ACW_hostQAResults];
};
diag_log format ["[ACW][HOSTQA] BEGIN phase=%1 multiplayer=%2 server=%3 interface=%4",_phase,isMultiplayer,isServer,hasInterface];
["HOST_MULTIPLAYER",isMultiplayer] call _assert;
["HOST_SERVER",isServer && {!isDedicated}] call _assert;
["HOST_INTERFACE",hasInterface] call _assert;
if (!isMultiplayer || {!isServer} || {!hasInterface}) exitWith {call _finish;};
private _deadline = diag_tickTime + 120;
waitUntil {uiSleep 0.2; diag_tickTime > _deadline || {!isNull player && {isPlayer player} && {!isNull findDisplay 46}}};
// Loading displays deliberately have no map timer. Retire menu timers from the first mission frame.
if(!isNil{uiNamespace getVariable "ACW_hostBootTick"})then{uiNamespace setVariable["ACW_hostBootNext",0];call(uiNamespace getVariable "ACW_hostBootTick");};
["HOST_PLAYER_LOCAL",!isNull player && {local player} && {isPlayer player}] call _assert;
if (isNull player) exitWith {call _finish;};
// playableUnits contains AI-enabled lobby roles; purchased units must not inflate this count.
private _slots = +playableUnits;
_slots pushBackUnique player;
["HOST_PLAYABLE_SLOTS_12",count _slots == 12,count _slots] call _assert;
["HOST_AI_SLOTS_11",{alive _x && {!isPlayer _x}} count _slots == 11,{alive _x && {!isPlayer _x}} count _slots] call _assert;
["HOST_PLAYER_COMMANDER",leader group player == player && {player == missionNamespace getVariable ["ACW_player",objNull]},[player,leader group player]] call _assert;
private _hostPlayer = player;
ACW_qaObservedPlayer=player;
player addEventHandler["Killed",{diag_log format["[ACW][WATCHDOG] HOST_KILLED %1",_this];}];
addMissionEventHandler["EntityDeleted",{params["_entity"];if(_entity==missionNamespace getVariable["ACW_qaObservedPlayer",objNull])then{diag_log format["[ACW][WATCHDOG] HOST_DELETED time=%1 displays=%2",time,allDisplays apply{ctrlIDD _x}];};}];
addMissionEventHandler["Ended",{diag_log format["[ACW][WATCHDOG] MISSION_ENDED %1",_this];}];
// Exercise the original configuration UI. No variables are assigned to bypass its callbacks.
_deadline = diag_tickTime + 90;
waitUntil {uiSleep 0.2;diag_tickTime > _deadline || {!isNull findDisplay 8841}};
private _config = findDisplay 8841;
["HOST_NATIVE_CONFIG_OPEN",!isNull _config] call _assert;
if (isNull _config) exitWith {call _finish;};
private _setupDamage=damage player;
private _setupBlast=createVehicle["HelicopterExploSmall",getPosATL player,[],0,"CAN_COLLIDE"];
triggerAmmo _setupBlast;uiSleep 0.3;
["HOST_STARTUP_DAMAGE_GUARD",alive player && {damage player==_setupDamage} && {{isDamageAllowed _x}count units group player==0}]call _assert;
_deadline = diag_tickTime + 30;
waitUntil {uiSleep 0.2;diag_tickTime > _deadline || {{lbSize (_config displayCtrl _x) > 0} count [2103,2113,2108,2110] == 4}};
["HOST_NATIVE_FACTION_LISTS",{lbSize (_config displayCtrl _x) > 0} count [2103,2113,2108,2110] == 4] call _assert;
if (_phase == "factions") then {
 private _beforeSides = [SIDE_FRIENDLY,SIDE_ENEMY];
 private _enemySideControl = _config displayCtrl 2107;
 private _originalEnemyIndex = lbCurSel _enemySideControl;
 private _ownSideControl = _config displayCtrl 2111;
 private _ownValue = _ownSideControl lbValue lbCurSel _ownSideControl;
 private _sameIndex = -1;
 for "_i" from 0 to (lbSize _enemySideControl - 1) do {if ((_enemySideControl lbValue _i) == _ownValue) exitWith {_sameIndex = _i;};};
 if (_sameIndex >= 0) then {_enemySideControl lbSetCurSel _sameIndex;};
 uiSleep 1;
 (_config displayCtrl 2222) ctrlActivate true;
 uiSleep 0.5;
 ["HOST_NATIVE_EQUAL_SIDES_REJECTED",!isNull findDisplay 8841 && {isNull findDisplay 8842} && {[SIDE_FRIENDLY,SIDE_ENEMY] isEqualTo _beforeSides}] call _assert;
 _enemySideControl lbSetCurSel _originalEnemyIndex;uiSleep 0.5;
 {
  _x params ["_idc","_sideValue"];
  private _control = _config displayCtrl _idc;
  private _index = -1;
  for "_i" from 0 to (lbSize _control - 1) do {if ((_control lbValue _i) == _sideValue) exitWith {_index = _i;};};
  if (_index >= 0) then {_control lbSetCurSel _index;};
  uiSleep 0.5;
  _deadline = diag_tickTime + 30;
  waitUntil {uiSleep 0.2;diag_tickTime > _deadline || {!(missionNamespace getVariable ["ACW_setupFactionBusy",false]) && {ctrlEnabled (_config displayCtrl 2222)}}};
 } forEach [[2111,0],[2107,2]];
};
if(_phase=="repair")then{
 ACW_qaOldBase=+START_POSITION;
 private _choice=[START_POSITION getPos[2500,120],0,500,20]call ACW_fnc_safePos;
 if(count _choice==3)then{START_POSITION=+_choice;"marker_base"setMarkerPos START_POSITION;publicVariable "START_POSITION";};
};
private _selectedFactions = [];
private _selectedOK = true;
private _wantedFactions = if (_phase == "factions") then {[[2103,"OPF_F"],[2113,"OPF_G_F"],[2108,"IND_F"],[2110,"CIV_F"]]} else {[[2103,"BLU_F"],[2113,"BLU_G_F"],[2108,"OPF_F"],[2110,"CIV_F"]]};
{
 _x params ["_idc","_wanted"];
 private _control = _config displayCtrl _idc;
 private _index = -1;
 for "_i" from 0 to (lbSize _control - 1) do {if ((_control lbData _i) == _wanted) exitWith {_index = _i;};};
 if (_index < 0) then {_selectedOK = false;} else {
  _control lbSetCurSel _index;
  uiSleep 0.3;
  _deadline = diag_tickTime + 20;
  waitUntil {uiSleep 0.2;diag_tickTime > _deadline || {!(missionNamespace getVariable ["ACW_setupFactionBusy",false]) && {ctrlEnabled (_config displayCtrl 2222)} && {ctrlEnabled _control}}};
  _selectedFactions pushBack (_control lbData lbCurSel _control);
 };
} forEach _wantedFactions;
["HOST_NATIVE_FACTIONS_SELECTED",_selectedOK && {count _selectedFactions == 4},_selectedFactions] call _assert;
if (!_selectedOK) exitWith {call _finish;};
(_config displayCtrl 2222) ctrlActivate true;
_deadline = diag_tickTime + 30;
waitUntil {uiSleep 0.2;diag_tickTime > _deadline || {!isNull findDisplay 8842}};
["HOST_NATIVE_LOADOUT_OPEN",!isNull findDisplay 8842] call _assert;
if (isNull findDisplay 8842) exitWith {call _finish;};
["HOST_NATIVE_FACTIONS_COMMITTED",[FACTION_PLAYER,FACTION_FRIENDLY,FACTION_ENEMY,FACTION_CIV] isEqualTo _selectedFactions && {SIDE_FRIENDLY != SIDE_ENEMY}] call _assert;
private _editKit = {
 params ["_target","_label"];
 ((findDisplay 8842) displayCtrl 1002) ctrlActivate true;
 private _until = diag_tickTime + 60;
 waitUntil {uiSleep 0.2;diag_tickTime > _until || {!isNull (uiNamespace getVariable ["BIS_fnc_arsenal_display",displayNull])}};
 private _arsenal = (uiNamespace getVariable ["BIS_fnc_arsenal_display",displayNull]);
 private _correct = !isNull _arsenal && {missionNamespace getVariable ["BIS_fnc_arsenal_center",objNull] == _target};
 ["HOST_NATIVE_" + _label + "_ARSENAL",_correct] call _assert;
 if (!_correct) exitWith {false};
 // IDs from the installed ui_f defineResinclDesign.inc: headgear list 960+6, close 44448.
 private _list = _arsenal displayCtrl 966;
 _until = diag_tickTime + 30;
 waitUntil {uiSleep 0.2;diag_tickTime > _until || {lbSize _list > 1}};
 private _before = headgear _target;
 private _index = -1;
 for "_i" from 0 to (lbSize _list - 1) do {
  private _class = _list lbData _i;
  if (_class != "" && {_class != _before} && {isClass (configFile >> "CfgWeapons" >> _class)}) exitWith {_index = _i;};
 };
 private _wanted = if (_index >= 0) then {_list lbData _index} else {_before};
 if (_index >= 0) then {_list lbSetCurSel _index;};
 _until = diag_tickTime + 8;
 waitUntil {uiSleep 0.2;diag_tickTime > _until || {headgear _target == _wanted && {_wanted != _before}}};
 ["HOST_NATIVE_" + _label + "_KIT_EDIT",_index >= 0 && {headgear _target == _wanted} && {_wanted != _before},[_before,headgear _target]] call _assert;
 (_arsenal displayCtrl 44448) ctrlActivate true;
 _until = diag_tickTime + 15;
 waitUntil {uiSleep 0.2;diag_tickTime > _until || {isNull (uiNamespace getVariable ["BIS_fnc_arsenal_display",displayNull]) && {!isNull findDisplay 8842}}};
 isNull (uiNamespace getVariable ["BIS_fnc_arsenal_display",displayNull]) && {!isNull findDisplay 8842}
};
private _playerKitDone = [_hostPlayer,"PLAYER"] call _editKit;
if (!_playerKitDone) exitWith {call _finish;};
((findDisplay 8842) displayCtrl 1003) ctrlActivate true;
uiSleep 0.5;
private _preview = missionNamespace getVariable ["UNIT_SHOWCASE",objNull];
["HOST_NATIVE_AI_PREVIEW",!isNull _preview && {_preview != _hostPlayer} && {!isPlayer _preview}] call _assert;
if (isNull _preview || {_preview == _hostPlayer}) exitWith {call _finish;};
private _aiKitDone = [_preview,"AI"] call _editKit;
["HOST_PLAYER_IDENTITY_PRESERVED",player == _hostPlayer && {isPlayer _hostPlayer}] call _assert;
if (!_aiKitDone) exitWith {call _finish;};
((findDisplay 8842) displayCtrl 1000) ctrlActivate true;
_deadline=diag_tickTime+120;
waitUntil{uiSleep 0.1;diag_tickTime>_deadline || {!isNull findDisplay 8800}};
private _startupHQ=findDisplay 8800;
["HOST_STARTUP_TABS",!isNull _startupHQ && {([8830,8831,8832,8833,8834]findIf{!ctrlShown(_startupHQ displayCtrl _x) || {!ctrlEnabled(_startupHQ displayCtrl _x)}})<0}]call _assert;
if(!isNull _startupHQ)then{ACW_tab="ops";[]call ACW_fnc_refreshUI;["HOST_STARTUP_OPERATIONS",lbSize(_startupHQ displayCtrl 8810)==count ACW_contracts && {count ACW_contracts>0}]call _assert;};
_deadline = diag_tickTime + 180;
waitUntil {uiSleep 0.2; diag_tickTime > _deadline || {missionNamespace getVariable ["ACW_ready",false]}};
["HOST_READY",missionNamespace getVariable ["ACW_ready",false]] call _assert;
if (!(missionNamespace getVariable ["ACW_ready",false])) exitWith {call _finish;};
["HOST_STARTUP_DAMAGE_RESTORED",alive player && {isDamageAllowed player} && {count(missionNamespace getVariable["ACW_setupProtectedUnits",[]])==0}]call _assert;
if (_phase == "startup") exitWith {call _finish;};
_deadline=diag_tickTime+120;
waitUntil{uiSleep 0.2;diag_tickTime>_deadline || {!(missionNamespace getVariable["ACW_catalogLoading",true])}};
["HOST_CATALOG_READY",!(missionNamespace getVariable["ACW_catalogLoading",true])]call _assert;
if(missionNamespace getVariable["ACW_catalogLoading",true])exitWith{call _finish;};
if(_phase=="airdef")exitWith{
 []execVM "acw-airdefense-qa.sqf";
 _deadline=diag_tickTime+180;
 waitUntil{uiSleep 0.2;diag_tickTime>_deadline || {missionNamespace getVariable["ACW_airdefQADone",false]}};
 ["HOST_AIRDEF_FINISHED",missionNamespace getVariable["ACW_airdefQADone",false]]call _assert;call _finish;
};
if(_phase=="repair")exitWith{
 []execVM "acw-repair-qa.sqf";
 _deadline=diag_tickTime+240;
 waitUntil{uiSleep 0.2;diag_tickTime>_deadline || {missionNamespace getVariable["ACW_repairQADone",false]}};
 ["HOST_REPAIR_FINISHED",missionNamespace getVariable["ACW_repairQADone",false]]call _assert;
 call _finish;
};
if(_phase=="frontload")exitWith{
 [_phase]execVM "acw-frontline-qa.sqf";
 _deadline=diag_tickTime+800;
 waitUntil{uiSleep 0.2;diag_tickTime>_deadline || {missionNamespace getVariable["ACW_frontlineQADone",false]}};
 ["HOST_FRONTLINE_FINISHED",missionNamespace getVariable["ACW_frontlineQADone",false]]call _assert;
 call _finish;
};
if(_phase=="cruise")exitWith{
 []execVM "acw-cruise-qa.sqf";
 _deadline=diag_tickTime+700;
 waitUntil{uiSleep 0.2;diag_tickTime>_deadline || {missionNamespace getVariable["ACW_cruiseQADone",false]}};
 ["HOST_CRUISE_FINISHED",missionNamespace getVariable["ACW_cruiseQADone",false]]call _assert;
 call _finish;
};
if(_phase=="samlogistics")exitWith{
 []execVM "acw-samlogistics-qa.sqf";
 _deadline=diag_tickTime+350;
 waitUntil{uiSleep 0.2;diag_tickTime>_deadline || {missionNamespace getVariable["ACW_samlogisticsQADone",false]}};
 ["HOST_SAMLOGISTICS_FINISHED",missionNamespace getVariable["ACW_samlogisticsQADone",false]]call _assert;
 call _finish;
};
if(_phase=="integration")exitWith{
 []execVM "acw-host-integration-qa.sqf";
 _deadline=diag_tickTime+120;
 waitUntil{uiSleep 0.2;diag_tickTime>_deadline || {missionNamespace getVariable["ACW_hostIntegrationQADone",false]}};
 ["HOST_INTEGRATION_SUITE_FINISHED",missionNamespace getVariable["ACW_hostIntegrationQADone",false]]call _assert;
 call _finish;
};
["HOST_WORLD",worldName == "australia"] call _assert;
player allowDamage false;
if (_phase == "factions") exitWith {
 [] execVM "acw-host-factions-qa.sqf";
 _deadline = diag_tickTime + 180;
 waitUntil {uiSleep 0.2;diag_tickTime > _deadline || {missionNamespace getVariable ["ACW_hostFactionsQADone",false]}};
 ["HOST_FACTIONS_SUITE_FINISHED",missionNamespace getVariable ["ACW_hostFactionsQADone",false]] call _assert;
 call _finish;
};
if (_phase in ["save","load"]) exitWith {
 // A fresh load must run before purchases, operations or Zeus fixtures mutate the campaign.
 [_phase] execVM "acw-host-persistence-qa.sqf";
 private _saveDeadline = diag_tickTime + 180;
 waitUntil {uiSleep 0.2; diag_tickTime > _saveDeadline || {missionNamespace getVariable ["ACW_hostPersistenceQADone",false]}};
 ["HOST_PERSISTENCE_SUITE_FINISHED",missionNamespace getVariable ["ACW_hostPersistenceQADone",false]] call _assert;
 call _finish;
};
player setPosATL ACW_basePos;
ACW_tab = "shop";
[] call ACW_fnc_openUI;
[] call ACW_fnc_refreshUI;
uiSleep 0.5;
private _display = findDisplay 8800;
["HOST_UI_OPEN",!isNull _display] call _assert;
if (!isNull _display) then {
 // Derive eligibility independently from the live engine config, not the catalog's cache.
 private _eligible = ("getNumber (_x >> 'scope') == 2 && {getText (_x >> 'displayName') != ''}" configClasses (configFile >> "CfgVehicles")) apply {configName _x};
 _eligible = _eligible select {(_x isKindOf "LandVehicle" || {_x isKindOf "Air"} || {_x isKindOf "Ship"} || {_x isKindOf "CAManBase"}) && {!(_x isKindOf "CAManBase") || {[_x]call ACW_fnc_unitClassAllowed}}};
 private _catalogClasses = ACW_catalog apply {toLower (_x select 3)};
 private _missing = _eligible select {!(toLower _x in _catalogClasses)};
 ["HOST_CATALOG_ALL_PUBLIC_CLASSES",count _eligible > 0 && {count _missing == 0},[count _eligible,count ACW_catalog,_missing select [0,12]]] call _assert;
 private _list = _display displayCtrl 8810;
 private _category = _display displayCtrl 8812;
 private _faction = _display displayCtrl 8814;
 private _search = _display displayCtrl 8813;
 private _visibleRows = {private _rows = [];for "_i" from 0 to (lbSize _list - 1) do {_rows pushBack (ACW_catalog select parseNumber (_list lbData _i));};_rows};
 _category lbSetCurSel 1;uiSleep 0.3;
 private _rows = call _visibleRows;
 ["HOST_CATALOG_FILTER_CATEGORY",count _rows > 0 && {count _rows < count ACW_catalog} && {(_rows findIf {(_x select 1) != (_category lbText lbCurSel _category)}) < 0}] call _assert;
 _category lbSetCurSel 0;uiSleep 0.2;
 _faction lbSetCurSel 1;uiSleep 0.3;
 _rows = call _visibleRows;
 ["HOST_CATALOG_FILTER_FACTION",count _rows > 0 && {count _rows < count ACW_catalog} && {(_rows findIf {(_x select 6) != (_faction lbData lbCurSel _faction)}) < 0}] call _assert;
 _faction lbSetCurSel 0;uiSleep 0.2;
 private _needle = toLower ((ACW_catalog select 0) select 3);
 // Force the overlap that used to discard the last key-up while a list refresh was active.
 _display setVariable["ACW_refreshing",true];
 _search ctrlSetText _needle;
 private _searchCallback = compile getText (missionConfigFile >> "ACW_Command" >> "controls" >> "Search" >> "onKeyUp");
 [_search,0,false,false,false] call _searchCallback;
 uiSleep 0.1;_display setVariable["ACW_refreshing",false];
 private _filterUntil=diag_tickTime+5;
 waitUntil{uiSleep 0.1;diag_tickTime>_filterUntil || {!(_display getVariable["ACW_refreshing",false]) && {ACW_shopSearch==_needle} && {!(_display getVariable["ACW_filterPending",false])} && {(_display getVariable["ACW_filterKey",""])==str[ACW_shopCategory,ACW_shopFaction,_needle,ACW_catalogVersion]}}};
 _rows = call _visibleRows;
 private _expected = ACW_catalog select {(toLower ((_x select 2)+" "+(_x select 3)+" "+(_x select 7))) find _needle >= 0};
 ["HOST_CATALOG_FILTER_SEARCH",count _expected > 0 && {_rows isEqualTo(_expected select[0,200])} && {count(_display getVariable["ACW_filteredIndices",[]])==count _expected},[count _rows,count _expected,ACW_shopCategory,ACW_shopFaction,ACW_shopSearch]] call _assert;
 _search ctrlSetText "";[_search,0,false,false,false] call _searchCallback;uiSleep 0.3;
 ["HOST_CATALOG_FILTER_RESET",lbSize _list ==(count ACW_catalog min 200) && {count(_display getVariable["ACW_filteredIndices",[]])==count ACW_catalog}] call _assert;
 if(count ACW_catalog>200)then{["pageNext"]call ACW_fnc_uiAction;["HOST_CATALOG_NEXT_PAGE",ACW_shopPage==1 && {parseNumber(_list lbData 0)==200}]call _assert;["pagePrev"]call ACW_fnc_uiAction;};
 private _selectCatalog = {
  params ["_index"];
  ACW_shopPage=floor(_index/200);[]call ACW_fnc_refreshUI;
  private _visibleIndex = -1;
  for "_i" from 0 to (lbSize _list - 1) do {if ((_list lbData _i) == str _index) exitWith {_visibleIndex = _i;};};
  if (_visibleIndex >= 0) then {_list lbSetCurSel _visibleIndex;};
  _visibleIndex >= 0
 };
 // Fixture budget, followed by the real purchase control and a precise balance delta.
 DCW_SCORE = 20000;
 private _dynamicIndex = ACW_catalog findIf {(_x select 0) find "mod_" == 0 && {(_x select 3) isKindOf "Car"} && {getNumber (configFile >> "CfgVehicles" >> (_x select 3) >> "isUav") != 1}};
 if (missionNamespace getVariable ["ACW_hostQAExpectModVehicle",false]) then {
  _dynamicIndex = ACW_catalog findIf {(_x select 0) find "mod_" == 0 && {(_x select 3) isKindOf "Car"} && {private _class = toLower (_x select 3);_class find "cup_" == 0 || {_class find "rhs" == 0}}};
 };
 private _boughtDynamic = false;
 if (_dynamicIndex >= 0 && {[_dynamicIndex] call _selectCatalog}) then {
  private _beforeAssets = +ACW_assets;
  private _beforeMoney = DCW_SCORE;
  (_display displayCtrl 8820) ctrlActivate true;uiSleep 1.2;
  private _added = ACW_assets - _beforeAssets;
  private _row = ACW_catalog select _dynamicIndex;
  _boughtDynamic = count _added == 1 && {alive (_added select 0)} && {typeOf (_added select 0) == (_row select 3)} && {DCW_SCORE == _beforeMoney - (_row select 4)};
 };
 ["HOST_DYNAMIC_VEHICLE_PURCHASE",_boughtDynamic,_dynamicIndex] call _assert;
 if (missionNamespace getVariable ["ACW_hostQAExpectModVehicle",false]) then {["HOST_MOD_VEHICLE_PURCHASE",_boughtDynamic,_dynamicIndex] call _assert;};
 private _medicIndex = ACW_catalog findIf {(_x select 0) == "medic"};
 private _beforeUnits = units group player;
 private _beforeScore = DCW_SCORE;
 if (_medicIndex >= 0 && {[_medicIndex] call _selectCatalog}) then {
  (_display displayCtrl 8820) ctrlActivate true;
  uiSleep 1;
  private _new = (units group player) - _beforeUnits;
  ["HOST_PERSONAL_AI_PURCHASE",count _new == 1 && {local (_new select 0)} && {DCW_SCORE == _beforeScore - ((ACW_catalog select _medicIndex) select 4)}] call _assert;
 } else {["HOST_PERSONAL_AI_PURCHASE",false,"medic catalog entry missing"] call _assert;};
 private _teamIndex = ACW_catalog findIf {(_x select 0) == "team_rifle"};
 private _beforeGroups = +ACW_groups;
 _beforeScore = DCW_SCORE;
 if (_teamIndex >= 0 && {[_teamIndex] call _selectCatalog}) then {
  (_display displayCtrl 8820) ctrlActivate true;
  uiSleep 1;
  private _newGroups = ACW_groups - _beforeGroups;
  ["HOST_HC_GROUP_PURCHASE",count _newGroups == 1 && {count units (_newGroups select 0) == 6} && {DCW_SCORE == _beforeScore - ((ACW_catalog select _teamIndex) select 4)}] call _assert;
  if (count _newGroups == 1) then {
   private _group = _newGroups select 0;
   _deadline = diag_tickTime + 6;
   waitUntil {uiSleep 0.2;diag_tickTime > _deadline || {_group in hcAllGroups player}};
   ["HOST_HC_REGISTERED",_group in hcAllGroups player] call _assert;
   [_group,"MOVE",ACW_basePos getPos [80,150]] call ACW_fnc_order;
   ["HOST_HC_MOVE",(_group getVariable ["ACW_order",""]) == "MOVE" && {count waypoints _group > 0}] call _assert;
   [_group,"HOLD"] call ACW_fnc_order;
  };
 } else {["HOST_HC_GROUP_PURCHASE",false,"team catalog entry missing"] call _assert;};
};
closeDialog 0;
[] execVM "acw-zeus-qa.sqf";
_deadline = diag_tickTime + 150;
waitUntil {uiSleep 0.2;diag_tickTime > _deadline || {missionNamespace getVariable ["ACW_zeusQADone",false]}};
["HOST_ZEUS_SUITE_FINISHED",missionNamespace getVariable ["ACW_zeusQADone",false]] call _assert;
if(_phase=="frontline")then{
 [_phase]execVM "acw-frontline-qa.sqf";
 _deadline=diag_tickTime+650;
 waitUntil{uiSleep 0.2;diag_tickTime>_deadline || {missionNamespace getVariable["ACW_frontlineQADone",false]}};
 ["HOST_FRONTLINE_FINISHED",missionNamespace getVariable["ACW_frontlineQADone",false]]call _assert;
};
call _finish;
