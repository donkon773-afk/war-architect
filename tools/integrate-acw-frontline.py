from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
R=ROOT/'missions/Australia_CivilWar_2035_Host.australia/acw'
def write(name, content):
    (R/name).write_text(content.strip()+'\n', encoding='utf-8')

write('fn_campaignAction.sqf',r'''
params ["_object","_key"];
if (_key!="RESTORE" || {!isServer} || {isNil "ACW_war"}) exitWith {};
private _count=0;
{
 if (!(_x get "done")) then {
  private _objects=_x get "objects";
  if ((_objects findIf {isNull _x})>=0 || {count _objects==0}) then {
   [_objects+(_x getOrDefault["guards",[]]),_x get "groups"] call ACW_fnc_warCleanup;
   _x set["spawned",false];_x set["objects",[]];_x set["groups",[]];_x set["guards",[]];_x set["nextSpawn",0];
   if (player distance2D (_x get "pos")<14000 || {_x getOrDefault["pinned",false]}) then {[_x]call ACW_fnc_warTargetSpawn;_count=_count+1;};
  };
 };
} forEach(ACW_war get "targets");
hint format["Восстановлено удалённых целей поблизости: %1. Дальние появятся при приближении; уничтоженные цели не возвращаются.",_count];
''')

write('fn_baseServices.sqf',r'''
/* Shared dispatch: original building/arsenal and a single support authority. */
params [["_service","",[""]]];
if (!hasInterface || {!isServer} || {!alive player} || {lifeState player=="INCAPACITATED"} || {missionNamespace getVariable["ACW_persistenceBusy",false]}) exitWith {false};
if (!(missionNamespace getVariable["ACW_ready",false])) exitWith {hint "Кампания ещё готовится.";false};
if (_service in ["BUILD","GARRISON","ARSENAL"] && {player distance2D ACW_basePos>350}) exitWith {hint "Для этого подойдите к штабу на 350 м.";false};
closeDialog 0;
switch true do {
 case (_service=="SUPPORT"): {ACW_gearMenu=false;ACW_tab="base";[]call ACW_fnc_baseRefresh;[]call ACW_fnc_openUI;};
 case (_service=="BUILD"): {[]spawn DCW_fnc_buildingDialog;};
 case (_service=="GARRISON"): {[]spawn DCW_fnc_recruitDialog;};
 case (_service=="RESTORE"): {[player,"RESTORE"]spawn ACW_fnc_campaignAction;};
 case (_service=="ARSENAL"): {
  ACW_gearUnits=(units group player) select {alive _x && {vehicle _x==_x} && {_x distance2D player<100}};
  ACW_baseServices=ACW_gearUnits apply {["GEAR_"+str(ACW_gearUnits find _x),format["Снаряжение: %1",name _x],"Полный оригинальный арсенал DCW для выбранного бойца. Боец должен находиться рядом пешком."]};
  ACW_gearMenu=true;ACW_tab="base";[]call ACW_fnc_openUI;
 };
 case (_service find "GEAR_"==0): {
  private _unit=(missionNamespace getVariable["ACW_gearUnits",[]]) param[parseNumber(_service select[5]),objNull];
  ACW_gearMenu=false;
  if (isNull _unit || {!alive _unit} || {_unit distance2D player>100} || {vehicle _unit!=_unit} || {player distance2D ACW_basePos>350}) exitWith {hint "Боец должен быть пешком у штаба рядом с вами.";};
  UNIT_SHOWCASE=_unit;[]spawn DCW_fnc_editLoadout;
 };
 case (_service find "SUP_"==0): {[_service select[4]]spawn ACW_fnc_supportRequest;};
 default {[_service]spawn ACW_fnc_baseAction;};
};
true
''')

def edit(name, old, new):
    file=R/name
    text=file.read_text(encoding='utf-8-sig')
    assert old in text,name
    file.write_text(text.replace(old,new,1),encoding='utf-8')

edit('fn_uiAction.sqf','''  if(_action=="third")then{
   private _v=vehicle player;
   if(_v==player || {player distance2D ACW_basePos>500} || {speed _v>2} || {DCW_SCORE<80})exitWith{hint "Обслуживание: сядьте в неподвижную технику у базы, нужно 80 очков.";};
   DCW_SCORE=DCW_SCORE-80;_v setDamage 0;_v setFuel 1;_v setVehicleAmmo 1;hint "Техника отремонтирована, заправлена и перевооружена.";[]call ACW_fnc_refreshUI;
  };''','''  if(_action=="third")then{closeDialog 0;[]spawn ACW_fnc_baseService;};''')
edit('fn_uiAction.sqf','if(_action=="secondary")then{if(player distance2D ACW_basePos>350)exitWith{hint "Арсенал доступен у штаба Перта.";};closeDialog 0;["Open",true]spawn BIS_fnc_arsenal;};','if(_action=="secondary")then{["ARSENAL"]call ACW_fnc_baseServices;};')
f=R/'fn_refreshUI.sqf';s=f.read_text(encoding='utf-8')
s=s.replace('ОБСЛУЖИТЬ · 80','ОБСЛУЖИТЬ НА БАЗЕ').replace('ПОДДЕРЖКА DCW','ОГНЕВАЯ ПОДДЕРЖКА').replace('АРСЕНАЛ НА БАЗЕ','АРСЕНАЛ ОТРЯДА')
start=s.index('(_d displayCtrl 8801) ctrlSetText')
end=s.index('\n',start)
s=s[:start]+'''private _war=missionNamespace getVariable["ACW_war",createHashMap];
private _strength=_war getOrDefault["strength",[100,100]];
(_d displayCtrl 8801) ctrlSetText format["Очки %1 | Штаб %2 | Контроль %3%% | Истощение: союзники %4%% / враг %5%%",floor DCW_SCORE,round((_war getOrDefault["hq",[0,0]])select 0),round(_war getOrDefault["control",0]),round(100-(_strength select 0)),round(100-(_strength select 1))];'''+s[end:]
f.write_text(s,encoding='utf-8')
f=R/'fn_init.sqf';s=f.read_text(encoding='utf-8')
a=s.index('ACW_baseServices=[');b=s.index('// The field HQ',a);s=s[:a]+'ACW_baseServices=[];\n'+s[b:]
a=s.index('player createDiaryRecord');b=s.index('ACW_ready=true;',a)
s=s[:a]+'''player createDiaryRecord ["Diary",["Южный крест — Превосходство","Хозяин сервера — командир; другие слоты можно заполнить ИИ. Стартовый выбор сторон, фракций и снаряжения — оригинальный DCW.<br/>Ctrl+F2 — штаб. Y — полный Zeus, двойной щелчок — редактирование объекта. Ctrl+Space — отдельные отряды.<br/>Снабжение: техника и авиация всех загруженных модов, личный состав и отдельные группы. Арсенал отряда позволяет выбрать конкретного бойца.<br/>Базы: оперативная база обслуживает технику 20 секунд за конечный запас; доставьте военный грузовик из ближайшей союзной точки, чтобы пополнить его. Лагеря дают быстрое перемещение при отсутствии боя.<br/>Главная цель: 70% карты, 70% истощения врага, все три командира и все ключевые объекты. Результаты обычных операций и боёв влияют на войну. Проценты в шапке штаба — потерянная боеспособность.<br/>Ликвидация офицеров и генералов временно снижает давление. Для ударов поддержки нужны ресурсы, подходящая дальность и состояние фронта; ПВО и РЛС врага ограничивают авиацию.<br/>Сохранение: Кампания → Сохранение. Продолжение — через новый запуск с теми же фракциями и начальной базой. Незавершённые разовые задания и снабжение при загрузке отменяются без награды; фронт, базы, цели и имущество сохраняются."]];
'''+s[b:];f.write_text(s,encoding='utf-8')
edit('war/fn_baseRefresh.sqf','if (isNil "ACW_war") exitWith {};','if (isNil "ACW_war" || {missionNamespace getVariable["ACW_gearMenu",false]}) exitWith {};')
print('Integrated HQ, arsenal and finite service')
