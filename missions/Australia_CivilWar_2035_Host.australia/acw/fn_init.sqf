if (!hasInterface || {!isServer}) exitWith {if(hasInterface)then{hint "Этой кампанией управляет хозяин локального сервера.";};};
if(missionNamespace getVariable["ACW_initStarted",false])exitWith{};
ACW_initStarted=true;
ACW_bootState="SETUP";
ACW_intel=0; ACW_active=createHashMap; ACW_serial=0; ACW_tab="campaign";
ACW_ready=false;ACW_uiReady=false; ACW_victory=false;
waitUntil {sleep 0.2; !isNull player && {missionNamespace getVariable ["DCW_clientReady",false]}};
ACW_bootState="STARTING";
group player selectLeader player;
enableSaving [false,false];
ACW_basePos=+START_POSITION;
[] call ACW_fnc_contracts;
ACW_baseServices=[];
// The field HQ must exist before any enumeration of a large mod collection.
ACW_catalog=[];ACW_publicVehicles=[];ACW_groups=[];ACW_assets=[];
ACW_catalogLoading=true;ACW_catalogProcessed=0;ACW_catalogTotal=0;ACW_catalogVersion=0;
ACW_shopCategories=["Все типы"];ACW_shopFactions=[["","Все фракции"]];
ACW_shopCategory="Все типы";ACW_shopFaction="";ACW_shopSearch="";ACW_shopPage=0;
ACW_uiReady=true;ACW_bootState="LOADING_MODS";
[player]call ACW_fnc_playerActions;
[]call ACW_fnc_inputInit;
ACW_loopHandle=[]spawn ACW_fnc_loop;
diag_log "[ACW] UI_READY: HQ controls available before faction/catalog preparation.";
[]call ACW_fnc_openUI;
[] spawn ACW_fnc_zeusInit;
[] spawn ACW_fnc_zeusClient;
player setUnitTrait ["engineer",true];
player setUnitTrait ["explosiveSpecialist",true];
player setUnitTrait ["medic",true];
player setRank "COLONEL";
if (!isNil "ACW_hc") then {ACW_hc synchronizeObjectsAdd [player,ACW_hcSub];};
[]call ACW_fnc_factionSetup;
ACW_catalogHandle=[]spawn ACW_fnc_catalog;
private _start=[ACW_basePos,10,30,2] call ACW_fnc_safePos;
private _crate=createVehicle ["Box_NATO_Equip_F",_start,[],0,"NONE"];
ACW_arsenalCrate=_crate;
_crate setVariable ["DCW_disable_cache",true];
["AmmoboxInit",[_crate,true]] call BIS_fnc_arsenal;
_crate addAction ["Полевой штаб / покупки / операции",{[] call ACW_fnc_openUI}];
private _car=createVehicle [ACW_carClass,[ACW_basePos,25,60,5] call ACW_fnc_safePos,[],0,"NONE"];
_car setVariable ["DCW_disable_cache",true]; _car setVariable ["ACW_owned",true];
ACW_assets pushBack _car;
private _baseMarker=createMarker ["ACW_HQ",ACW_basePos];
_baseMarker setMarkerType "b_hq";_baseMarker setMarkerColor "ColorWEST";_baseMarker setMarkerText "Южный крест — штаб, арсенал и снабжение";
[] call ACW_fnc_campaign;
player createDiaryRecord ["Diary",["Южный крест — Превосходство","Хозяин сервера — командир; другие слоты можно заполнить ИИ. Стартовый выбор сторон, фракций и снаряжения — оригинальный DCW.<br/>Ctrl+F2 — штаб. Y — полный Zeus, двойной щелчок — редактирование объекта. Ctrl+Space — отдельные отряды.<br/>Снабжение: техника и авиация всех загруженных модов, личный состав и отдельные группы. Арсенал отряда позволяет выбрать конкретного бойца.<br/>Базы: оперативная база обслуживает технику 20 секунд за конечный запас; доставьте военный грузовик из ближайшей союзной точки, чтобы пополнить его. Лагеря дают быстрое перемещение при отсутствии боя.<br/>Главная цель: 70% карты, 70% истощения врага, все три командира и все ключевые объекты. Результаты обычных операций и боёв влияют на войну. Проценты в шапке штаба — потерянная боеспособность.<br/>Ликвидация офицеров и генералов временно снижает давление. Для ударов поддержки нужны ресурсы, подходящая дальность и состояние фронта; ПВО и РЛС врага ограничивают авиацию.<br/>Сохранение: Кампания → Сохранение. Продолжение — через новый запуск с теми же фракциями и начальной базой. Незавершённые разовые задания и снабжение при загрузке отменяются без награды; фронт, базы, цели и имущество сохраняются."]];
ACW_ready=true;
ACW_bootState="READY";
// End setup-only protection after DCW has placed the squad and the base is ready.
{_x params["_unit","_damageAllowed"];if(!isNull _unit)then{_unit allowDamage _damageAllowed;};}forEach(missionNamespace getVariable["ACW_setupProtectedUnits",[]]);
ACW_setupProtectedUnits=[];
// The squad leaves the setup screens in a known state: every AI feature on, free stance, in formation,
// quick to take orders. The setup animations and freezes are undone elsewhere; this covers any that were missed.
{
 if (!isPlayer _x && {alive _x}) then {
  _x enableAI "ALL";_x stop false;_x forceSpeed -1;_x setUnitPos "AUTO";
  _x setSkill ["commanding",1];_x setSkill ["general",1];_x setSkill ["courage",1];_x allowFleeing 0;
  _x doFollow player;
 };
} forEach units group player;
(group player) setCombatMode "YELLOW";(group player) setSpeedMode "NORMAL";
[player]call ACW_fnc_playerActions;
[]call ACW_fnc_inputInit;
[] spawn ACW_fnc_persistenceInit;
diag_log format ["[ACW] READY world=%1 shop=%2 contracts=%3 catalogLoading=%4",worldName,count ACW_catalog,count ACW_contracts,ACW_catalogLoading];
hint "Австралия 2035: Южный крест\nCtrl+F2 — полевой штаб\nY — полный Zeus\nНачните с разведывательных операций: они раскроют командиров.";
