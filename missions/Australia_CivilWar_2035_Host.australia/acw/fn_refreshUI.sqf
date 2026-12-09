disableSerialization;
private _d=uiNamespace getVariable ["ACW_display",displayNull];
if(isNull _d || {_d getVariable["ACW_refreshing",false]})exitWith{};
_d setVariable["ACW_refreshing",true];
private _list=_d displayCtrl 8810;
private _old=lbCurSel _list;
private _oldData=_list lbData _old;
private _tab=missionNamespace getVariable ["ACW_tab","campaign"];
private _same=(_d getVariable ["ACW_tab",""])==_tab;
_d setVariable ["ACW_tab",_tab];
private _war=missionNamespace getVariable["ACW_war",createHashMap];
private _strength=_war getOrDefault["strength",[100,100]];
(_d displayCtrl 8801) ctrlSetText format["Очки %1 | Штаб %2 | Контроль %3%% | Истощение: союзники %4%% / враг %5%%",floor DCW_SCORE,round((_war getOrDefault["hq",[0,0]])select 0),round(_war getOrDefault["control",0]),round(100-(_strength select 0)),round(100-(_strength select 1))];
{(_d displayCtrl _x)ctrlShow(_tab=="shop");}forEach[8812,8813,8814,8815,8850,8851,8852];
private _lp=ctrlPosition _list;_lp set[1,safezoneY+safezoneH*(if(_tab=="shop")then{0.35}else{0.30})];_lp set[3,safezoneH*(if(_tab=="shop")then{0.33}else{0.42})];_list ctrlSetPosition _lp;_list ctrlCommit 0;
private _dp=ctrlPosition(_d displayCtrl 8811);_dp set[1,_lp select 1];_dp set[3,_lp select 3];(_d displayCtrl 8811)ctrlSetPosition _dp;(_d displayCtrl 8811)ctrlCommit 0;
if(_tab=="shop" && {missionNamespace getVariable["ACW_catalogLoading",true]})exitWith{
 lbClear _list;
 {(_d displayCtrl _x)ctrlEnable false;}forEach[8812,8813,8814,8820,8850,8851];
 (_d displayCtrl 8820)ctrlSetText "ПОДГОТОВКА КАТАЛОГА";(_d displayCtrl 8821)ctrlSetText "АРСЕНАЛ ОТРЯДА";(_d displayCtrl 8821)ctrlEnable true;(_d displayCtrl 8822)ctrlSetText "ОБСЛУЖИТЬ НА БАЗЕ";
 (_d displayCtrl 8852)ctrlSetText format["Загружено: %1 / %2",ACW_catalogProcessed,ACW_catalogTotal];
 (_d displayCtrl 8811)ctrlSetStructuredText parseText "<t size='1.2' color='#55D9BE'>Загрузка техники из модов</t><br/><br/>Каталог готовится в фоне. Остальные вкладки штаба уже доступны. Здесь появится техника всех подключённых модов; поиск, фракции и страницы помогут выбрать нужную.";
 _d setVariable["ACW_refreshing",false];
};
private _filterKey=str[ACW_shopCategory,ACW_shopFaction,toLower ACW_shopSearch,ACW_catalogVersion];
private _shopKey=str[_filterKey,ACW_shopPage];
if(_tab=="shop" && {_same} && {_d getVariable["ACW_shopKey",""]==_shopKey})exitWith{_d setVariable["ACW_refreshing",false];["select"]call ACW_fnc_uiAction;};
_d setVariable ["ACW_refreshing",true];
lbClear _list;
switch _tab do {
 case "shop": {
  {(_d displayCtrl _x)ctrlEnable true;}forEach[8812,8813,8814];
  if(_d getVariable["ACW_filtersVersion",-1]!=ACW_catalogVersion)then{_d setVariable["ACW_filtersReady",false];_d setVariable["ACW_filtersVersion",ACW_catalogVersion];};
  if(!(_d getVariable["ACW_filtersReady",false]))then{
   private _category=_d displayCtrl 8812;lbClear _category;
   {_category lbAdd _x;}forEach ACW_shopCategories;
   _category lbSetCurSel(ACW_shopCategories find ACW_shopCategory);
   private _faction=_d displayCtrl 8814;lbClear _faction;
   {private _i=_faction lbAdd(_x select 1);_faction lbSetData[_i,_x select 0];}forEach ACW_shopFactions;
   _faction lbSetCurSel(ACW_shopFactions findIf{(_x select 0)==ACW_shopFaction});
   (_d displayCtrl 8813)ctrlSetText ACW_shopSearch;
   _d setVariable["ACW_filtersReady",true];
  };
  if(_d getVariable["ACW_filterKey",""]!=_filterKey)then{
  private _indices=[];
  private _search=toLower ACW_shopSearch;
  {
   private _match=(ACW_shopCategory=="Все типы" || {(_x select 1)==ACW_shopCategory}) && {ACW_shopFaction=="" || {(_x param[6,""])==ACW_shopFaction}};
   if(_match && {_search=="" || {(_x select 8)find _search>=0}})then{_indices pushBack _forEachIndex;};
  }forEach ACW_catalog;
  _d setVariable["ACW_filteredIndices",_indices];_d setVariable["ACW_filterKey",_filterKey];
  };
  private _indices=_d getVariable["ACW_filteredIndices",[]];
  private _pages=(ceil(count _indices/200))max 1;
  ACW_shopPage=(ACW_shopPage max 0)min(_pages-1);_d setVariable["ACW_shopPages",_pages];
  {
   private _row=ACW_catalog select _x;
   private _i=_list lbAdd format["%1  |  %2",_row select 4,_row select 2];_list lbSetData[_i,str _x];
  }forEach(_indices select[ACW_shopPage*200,200]);
  (_d displayCtrl 8850)ctrlEnable(ACW_shopPage>0);(_d displayCtrl 8851)ctrlEnable(ACW_shopPage<_pages-1);
  (_d displayCtrl 8852)ctrlSetText format["%1 / %2 · %3 позиций",ACW_shopPage+1,_pages,count _indices];
  _d setVariable["ACW_shopKey",str[_filterKey,ACW_shopPage]];
  (_d displayCtrl 8820) ctrlSetText "КУПИТЬ";(_d displayCtrl 8821) ctrlSetText "АРСЕНАЛ ОТРЯДА";(_d displayCtrl 8822) ctrlSetText "ОБСЛУЖИТЬ НА БАЗЕ";
 };
 case "ops": {
  {private _i=_list lbAdd format["+%1  |  %2",_x select 3,_x select 1];_list lbSetData [_i,str _forEachIndex];}forEach ACW_contracts;
  (_d displayCtrl 8820) ctrlSetText "ПРИНЯТЬ ЗАДАНИЕ";(_d displayCtrl 8821) ctrlSetText "ОТМЕНИТЬ ТЕКУЩЕЕ";(_d displayCtrl 8822) ctrlSetText "ОГНЕВАЯ ПОДДЕРЖКА";
 };
 case "groups": {
  ACW_groups=ACW_groups select {!isNull _x && {({alive _x}count units _x)>0}};
  {private _i=_list lbAdd format["%1  |  %2 бойцов",groupId _x,{alive _x}count units _x];_list lbSetData [_i,str _forEachIndex];}forEach ACW_groups;
  (_d displayCtrl 8820) ctrlSetText "ПРИКАЗ НА КАРТЕ";(_d displayCtrl 8821) ctrlSetText "ЗА МНОЙ / СТОП";(_d displayCtrl 8822) ctrlSetText "ВЕРНУТЬ НА БАЗУ";
 };
 case "campaign": {
  {private _i=_list lbAdd format["%1  %2",if((_x select 3)=="SUCCEEDED")then{"[+]"}else{if((_x select 3)=="LOCKED")then{"[?]"}else{"[>]"}},_x select 0];_list lbSetData [_i,str _forEachIndex];}forEach (missionNamespace getVariable ["ACW_campaignRows",[]]);
  (_d displayCtrl 8820) ctrlSetText "ПОКАЗАТЬ НА КАРТЕ";(_d displayCtrl 8821) ctrlSetText "СОХРАНЕНИЕ";(_d displayCtrl 8822) ctrlSetText "ОТКРЫТЬ ZEUS";
 };
 case "base":{
  {private _i=_list lbAdd(_x select 1);_list lbSetData[_i,str _forEachIndex];}forEach ACW_baseServices;
  (_d displayCtrl 8820)ctrlSetText "ОТКРЫТЬ / ВЫПОЛНИТЬ";(_d displayCtrl 8821)ctrlSetText "СОХРАНЕНИЕ";(_d displayCtrl 8822)ctrlSetText "ОТКРЫТЬ ZEUS";
 };
};
_d setVariable ["ACW_refreshing",false];
private _restore=0;
if(_same)then{for "_i" from 0 to (lbSize _list-1)do{if(_list lbData _i==_oldData)exitWith{_restore=_i;};};};
_list lbSetCurSel _restore;
["select"]call ACW_fnc_uiAction;
