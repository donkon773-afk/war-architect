/* Player and allied headquarters share deployment, costs, crews, persistence and physical objects. */
params["_kind","_position",["_automatic",false]];
if(!isServer || {missionNamespace getVariable["ACW_persistenceBusy",false]})exitWith{false};
private _tier=switch _kind do{case "SAM1":{1};case "SAM2":{2};case "SAM3":{3};case "PATRIOT":{3};default{0}};
private _hqCost=[200,200,400,700]select _tier;private _price=[200,450,1000,1600]select _tier;
private _sector=[_position]call ACW_fnc_warNearest;
if(_sector get "owner"!=0 || {_sector get "contested"} || {((ACW_war get "hq")select 0)<_hqCost} || {!_automatic && {DCW_SCORE<_price}})exitWith{if(!_automatic)then{hint "Нужны безопасная союзная территория, очки и ресурс штаба.";};false};
if(!_automatic && {vehicle player!=player || {(allUnits findIf{alive _x && {side group _x==SIDE_ENEMY} && {_x distance2D _position<600}})>=0}})exitWith{hint "Развёртывание доступно пешком вне боя (без противника в 600 м).";false};
private _class=if(_tier==0)then{[0,"radar"]call ACW_fnc_warAssetClass}else{["","B_APC_Tracked_01_AA_F","B_SAM_System_01_F","B_SAM_System_03_F"]select _tier};
// The list for a tier depends only on the allied faction: found once, not on every deployment.
if(isNil "ACW_defenceMatchCache")then{ACW_defenceMatchCache=createHashMap;};
private _matchKey=str[_tier,FACTION_FRIENDLY];
private _matches=ACW_defenceMatchCache get _matchKey;
if(isNil "_matches")then{
 _matches=(missionNamespace getVariable["ACW_publicVehicles",[]])select{getText(configFile>>"CfgVehicles">>_x>>"faction")==FACTION_FRIENDLY && {private _p=[_x]call ACW_fnc_defenceProfile;(_p select 0)==(if(_tier==0)then{"radar"}else{"sam"}) && {(_p select 1)==_tier}}};
 if(_tier>0)then{_matches=_matches select{((_x call BIS_fnc_weaponsEntityType)findIf{(getArray(configFile>>"CfgWeapons">>_x>>"magazines")findIf{getNumber(configFile>>"CfgAmmo">>getText(configFile>>"CfgMagazines">>_x>>"ammo")>>"airLock")>0})>=0})>=0};};
 _matches=_matches select{toLower _x find "mim104"<0 && {toLower _x find "patriot"<0}};
 ACW_defenceMatchCache set[_matchKey,_matches];
};
if(count _matches>0)then{_class=_matches select 0;};
if(_kind=="PATRIOT")then{_class="pook_MIM104_PAC3_Base";};
if(!isClass(configFile>>"CfgVehicles">>_class))exitWith{hint "Класс этой установки не найден. Для Patriot нужен мод Pook SAM Pack.";false};
if(toLower _class find "mim104">=0 || {toLower _class find "patriot">=0})then{_price=6000;_hqCost=1400;};
if(((ACW_war get "hq")select 0)<_hqCost || {!_automatic && {DCW_SCORE<_price}})exitWith{if(!_automatic)then{hint "Patriot: нужно 6000 очков и 1400 ресурса штаба.";};false};
private _at=[_position,35,140,10]call ACW_fnc_safePos;
if(count _at!=3)exitWith{if(!_automatic)then{hint "Не найдено свободное место для комплекса.";};false};
private _spawn=[0,_class,_at,[],0]call ACW_fnc_warSpawn;
if(count(_spawn select 0)==0)exitWith{false};
private _vehicle=(_spawn select 0)select 0;_vehicle setPosATL _at;_vehicle setVectorUp surfaceNormal _at;
{_x setVariable["ACW_defence",true];if(!_automatic)then{_x setVariable["ACW_owned",true,true];ACW_assets pushBackUnique _x;};(ACW_war get "friendlyDefence")pushBackUnique _x;}forEach(_spawn select 0);
if(!_automatic)then{DCW_SCORE=DCW_SCORE-_price;};[0,0,-_hqCost]call ACW_fnc_warChange;
ACW_war set["lastDefence",(_spawn select 0)select 0];
[_position,12,"Развёртывание ПВО/РЛС"]call ACW_fnc_warActivity;
[format["%1 развернул %2. Ресурс штаба: −%3. Для противоракетной работы нужны живой расчёт, ракеты и прикрывающая РЛС.",if(_automatic)then{"Союзный штаб"}else{"Игрок"},getText(configFile>>"CfgVehicles">>_class>>"displayName"),_hqCost],true]call ACW_fnc_warLog;
[]call ACW_fnc_zeusSync;true
