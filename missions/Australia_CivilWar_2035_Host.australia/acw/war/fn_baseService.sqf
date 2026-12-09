if(!isServer || {isNil "ACW_war"} || {missionNamespace getVariable["ACW_persistenceBusy",false]})exitWith{false};
private _vehicle=vehicle player;
private _onFoot=_vehicle==player;
if(_onFoot)then{
 private _near=vehicles select{alive _x && {player distance2D _x<15} && {([typeOf _x]call ACW_fnc_defenceProfile)select 0 in["sam","radar"]} && {(crew _x findIf{side group _x==SIDE_FRIENDLY})>=0}};
 if(count _near>0)then{private _rank=_near apply{[player distance2D _x,_x]};_rank sort true;_vehicle=(_rank select 0)select 1;};
};
private _attending={if(_onFoot)then{vehicle player==player && {player distance2D _vehicle<15}}else{vehicle player==_vehicle}};
private _bases=(ACW_war get "bases")select{alive(_x get "object") && {_vehicle distance2D(_x get "pos")<(if(_onFoot)then{250}else{120})}};
if(_vehicle==player || {count _bases==0} || {abs speed _vehicle>2} || {(getPosATL _vehicle select 2)>5})exitWith{hint "Обслуживание: сядьте в неподвижную технику у базы (120 м), либо подойдите пешком на 15 м к союзному ПВО/РЛС в зоне базы (250 м).";false};
private _base=_bases select 0;
if(_base get "busy")exitWith{hint "Площадка уже обслуживает технику.";false};
private _sector=[_base get "pos"]call ACW_fnc_warNearest;
private _hostile={ (allUnits findIf{alive _x && {side group _x==SIDE_ENEMY} && {!captive _x} && {_x distance2D _vehicle<350}})>=0 };
if(_sector get "owner"!=0 || {_sector get "contested"} || {call _hostile})exitWith{hint "Обслуживание невозможно: база под огнём или в захваченном районе.";false};
private _rounds=0;private _capacity=0;
{private _count=getNumber(configFile>>"CfgMagazines">>(_x select 0)>>"count");_capacity=_capacity+_count;_rounds=_rounds+(_x select 2);}forEach magazinesAllTurrets _vehicle;
private _fraction=if(_capacity>0)then{(_rounds/_capacity)min 1}else{1};
private _price=["service",[damage _vehicle,fuel _vehicle,_fraction,_vehicle isKindOf "Tank" || {_vehicle isKindOf "Air"}]]call ACW_fnc_warRules;
if(_price==0)exitWith{hint "Техника уже полностью исправна и снабжена.";false};
if((_base get "stock")<_price)exitWith{hint format["Не хватает запаса базы: нужно %1, осталось %2. Возьмите логистическое снабжение этой базы.",_price,_base get "stock"];false};
_base set["busy",true];_base set["stock",(_base get "stock")-_price];
private _start=getPosATL _vehicle;private _startDamage=damage _vehicle;
private _end=time+(ACW_warConfig get "serviceSeconds");
hint format["Обслуживание: %1 секунд. Расход %2 ресурса базы. Не двигайтесь.",ACW_warConfig get "serviceSeconds",_price];
waitUntil{sleep 1;time>=_end || {!alive _vehicle} || {!alive(_base get "object")} || {!(call _attending)} || {_vehicle distance2D _start>4} || {damage _vehicle>_startDamage+0.02} || {call _hostile}};
private _ok=time>=_end && {alive _vehicle} && {alive(_base get "object")} && {call _attending} && {_vehicle distance2D _start<=4} && {damage _vehicle<=_startDamage+0.02} && {!(call _hostile)};
if(_ok)then{
 [_base get "pos",6,"Обслуживание техники"]call ACW_fnc_warActivity;
 _vehicle setDamage 0;_vehicle setFuel 1;_vehicle setVehicleAmmo 1;
 hint format["Техника полностью отремонтирована, заправлена и перевооружена. На базе осталось %1 ресурса.",_base get "stock"];
}else{
 if(alive(_base get "object"))then{_base set["stock",((_base get "stock")+_price)min(_base get "capacity")];};
 hint "Обслуживание прервано. Неиспользованный ресурс возвращён уцелевшей базе.";
};
_base set["busy",false];[]call ACW_fnc_baseRefresh;_ok
