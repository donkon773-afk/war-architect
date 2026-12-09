disableSerialization;
private _d=uiNamespace getVariable ["ACW_display",displayNull];
if(isNull _d)exitWith{};
private _list=_d displayCtrl 8810;
private _old=lbCurSel _list;
private _tab=missionNamespace getVariable ["ACW_tab","campaign"];
private _same=(_d getVariable ["ACW_tab",""])==_tab;
_d setVariable ["ACW_tab",_tab];
(_d displayCtrl 8801) ctrlSetText format ["Ресурсы: %1 очк.     Разведданные: %2     %3",floor DCW_SCORE,ACW_intel,if(count ACW_active>0)then{"В работе: "+(ACW_active get "title")}else{"Операция не выбрана"}];
_d setVariable ["ACW_refreshing",true];
lbClear _list;
switch _tab do {
 case "shop": {
  {private _i=_list lbAdd format["%1  |  %2",_x select 4,_x select 2];_list lbSetData [_i,str _forEachIndex];}forEach ACW_catalog;
  (_d displayCtrl 8820) ctrlSetText "КУПИТЬ";(_d displayCtrl 8821) ctrlSetText "АРСЕНАЛ НА БАЗЕ";(_d displayCtrl 8822) ctrlSetText "ОБСЛУЖИТЬ · 80";
 };
 case "ops": {
  {private _i=_list lbAdd format["+%1  |  %2",_x select 3,_x select 1];_list lbSetData [_i,str _forEachIndex];}forEach ACW_contracts;
  (_d displayCtrl 8820) ctrlSetText "ПРИНЯТЬ ЗАДАНИЕ";(_d displayCtrl 8821) ctrlSetText "ОТМЕНИТЬ ТЕКУЩЕЕ";(_d displayCtrl 8822) ctrlSetText "ПОДДЕРЖКА DCW";
 };
 case "groups": {
  ACW_groups=ACW_groups select {!isNull _x && {({alive _x}count units _x)>0}};
  {private _i=_list lbAdd format["%1  |  %2 бойцов",groupId _x,{alive _x}count units _x];_list lbSetData [_i,str _forEachIndex];}forEach ACW_groups;
  (_d displayCtrl 8820) ctrlSetText "ПРИКАЗ НА КАРТЕ";(_d displayCtrl 8821) ctrlSetText "ЗА МНОЙ / СТОП";(_d displayCtrl 8822) ctrlSetText "ВЕРНУТЬ НА БАЗУ";
 };
 case "campaign": {
  {private _i=_list lbAdd format["%1  %2",if((_x select 3)=="SUCCEEDED")then{"[+]"}else{if((_x select 3)=="LOCKED")then{"[?]"}else{"[>]"}},_x select 0];_list lbSetData [_i,str _forEachIndex];}forEach (missionNamespace getVariable ["ACW_campaignRows",[]]);
  (_d displayCtrl 8820) ctrlSetText "ПОКАЗАТЬ НА КАРТЕ";(_d displayCtrl 8821) ctrlSetText "СОХРАНИТЬ ИГРУ";(_d displayCtrl 8822) ctrlSetText "ОТКРЫТЬ ZEUS";
 };
};
_d setVariable ["ACW_refreshing",false];
_list lbSetCurSel (if(_same && {_old>=0 && {_old<lbSize _list}})then{_old}else{0});
["select"]call ACW_fnc_uiAction;
