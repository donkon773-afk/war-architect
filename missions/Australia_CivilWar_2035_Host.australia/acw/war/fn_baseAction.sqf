ACW_loadAvailable=false;
params ["_action",["_id",""]];
if(!isServer || {!hasInterface} || {isNil "ACW_war"} || {!alive player} || {missionNamespace getVariable["ACW_persistenceBusy",false]})exitWith{false};
if(_action in["RADAR","SAM1","SAM2","SAM3","PATRIOT"])exitWith{[_action,getPosATL player,false]call ACW_fnc_defenceBuild};
if(_action=="SAM_DECLINE")exitWith{
 private _convoy=missionNamespace getVariable["ACW_samConvoy",createHashMap];
 if(count _convoy==0)exitWith{false};
 if(count ACW_active>0 && {ACW_active get "id"==_convoy get "id"})then{[false,"Вы отказались от участия. Союзная колонна продолжает доставку."]call ACW_fnc_finish;};
 _convoy set["accepted",false];_convoy set["declined",true];
 hint "Запрос отклонён. Репутация сохранена; союзники доставляют боекомплект своими силами.";
 []call ACW_fnc_baseRefresh;true
};
if(_action=="SAM_MAP")exitWith{
 private _convoy=missionNamespace getVariable["ACW_samConvoy",createHashMap];
 if(count _convoy==0)exitWith{false};
 closeDialog 0;openMap true;mapAnimAdd[0.3,0.12,getPosATL(_convoy get "truck")];mapAnimCommit;true
};
if(_action in["FOB","CAMP"])exitWith{
 private _sector=[getPosATL player]call ACW_fnc_warNearest;
 private _enemy=(allUnits findIf{alive _x && {side group _x==SIDE_ENEMY} && {!captive _x} && {_x distance2D player<600}})>=0;
 if(vehicle player!=player || {surfaceIsWater getPosATL player} || {count _sector==0} || {_sector get "owner"!=0} || {_sector get "contested"} || {_enemy})exitWith{hint "Развёртывание доступно пешком на безопасной союзной территории, без противника в 600 м.";false};
 private _all=(ACW_war get "bases")+(ACW_war get "camps");
 if((_all findIf{alive(_x get "object") && {player distance2D(_x get "pos")<300}})>=0)exitWith{hint "Рядом уже есть база или лагерь. Отойдите на 300 м.";false};
 private _camp=_action=="CAMP";private _list=ACW_war get(if(_camp)then{"camps"}else{"bases"});
 private _limit=ACW_warConfig get(if(_camp)then{"campLimit"}else{"baseLimit"});
 if({_x get "kind"!="HQ" && {alive(_x get "object")}}count _list>=_limit)exitWith{hint "Достигнут лимит действующих баз/лагерей.";false};
 private _cost=if(_camp)then{150}else{600};private _hqCost=if(_camp)then{0}else{200};
 if(DCW_SCORE<_cost || {((ACW_war get "hq")select 0)<_hqCost})exitWith{hint "Недостаточно очков или ресурса штаба.";false};
 private _base=[_action,getPosATL player,format["%1 %2",if(_camp)then{"Лагерь"}else{"Оперативная база"},count _list+1],if(_camp)then{0}else{ACW_warConfig get "baseInitial"}]call ACW_fnc_baseCreate;
 if(count _base==0)exitWith{hint "Не найдено безопасное место. Ресурсы сохранены.";false};
 DCW_SCORE=DCW_SCORE-_cost;[0,0,-_hqCost]call ACW_fnc_warChange;
 [format["Развёрнут объект: %1.",_base get "title"],true]call ACW_fnc_warLog;
 []call ACW_fnc_baseRefresh;[true]call ACW_fnc_zeusSync;true
};
if(_action=="SERVICE")exitWith{[]spawn ACW_fnc_baseService;true};
if(_action=="LOG")exitWith{[_id]call ACW_fnc_logisticsStart};
if(_action=="TRAVEL")exitWith{
 private _all=(ACW_war get "bases")+(ACW_war get "camps");
 private _dest=_all select{_x get "id"==_id && {alive(_x get "object")}};
 private _sources=_all select{alive(_x get "object") && {player distance2D(_x get "pos")<100}};
 if(count _dest!=1 || {count _sources==0} || {vehicle player!=player} || {lifeState player=="INCAPACITATED"})exitWith{hint "Для перемещения выйдите из техники у действующей базы или лагеря (до 100 м).";false};
 private _to=(_dest select 0)get "pos";
 private _sector=[_to]call ACW_fnc_warNearest;
 private _sourceSector=[getPosATL player]call ACW_fnc_warNearest;
 if(_sector get "owner"!=0 || {_sourceSector get "owner"!=0} || {_sector get "contested"} || {_sourceSector get "contested"})exitWith{hint "Отправление или пункт назначения находится под угрозой захвата.";false};
 if((allUnits findIf{alive _x && {side group _x==SIDE_ENEMY} && {!captive _x} && {(_x distance2D player<600) || {_x distance2D _to<600}}})>=0)exitWith{hint "Быстрое перемещение запрещено: противник рядом с маршрутом отправления/прибытия.";false};
 private _team=units group player select{alive _x && {vehicle _x==_x} && {_x distance2D player<70} && {lifeState _x!="INCAPACITATED"}};
 private _placements=[];private _ok=true;
 {private _anchor=_to getPos[8+_forEachIndex*2,(_forEachIndex*137)mod 360];private _at=_anchor findEmptyPosition[0,10,typeOf _x];if(count _at!=3 || {surfaceIsWater _at} || {(_placements findIf{_x distance2D _at<1.2})>=0})exitWith{_ok=false;};_placements pushBack _at;}forEach _team;
 if(!_ok)exitWith{hint "Недостаточно безопасного места для отряда.";false};
 closeDialog 0;{_x setPosATL(_placements select _forEachIndex);}forEach _team;
 [format["Отряд переместился: %1.",(_dest select 0)get "title"],true]call ACW_fnc_warLog;true
};
if(_action=="LOG_MAP")exitWith{private _l=missionNamespace getVariable["ACW_logistics",createHashMap];if(count _l>0)then{closeDialog 0;openMap true;mapAnimAdd[0.3,0.1,getPosATL(_l get "truck")];mapAnimCommit;};true};
if(_action=="LOG_CANCEL")exitWith{[false,"Операция снабжения отменена."]call ACW_fnc_logisticsFinish};
false
