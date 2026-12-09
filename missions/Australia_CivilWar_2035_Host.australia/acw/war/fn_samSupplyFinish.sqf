params["_success","_reason"];
private _c=missionNamespace getVariable["ACW_samConvoy",createHashMap];if(count _c==0)exitWith{false};
ACW_samConvoy=createHashMap;ACW_war set["nextSamSupply",time+360];
private _target=_c get "target";private _truck=_c get "truck";
private _helped=_success && {_c get "accepted"} && {if(_c get "mode"=="delivery")then{_c get "driven">=300}else{_c get "participation">=45}};
if(_success && {alive _target})then{
 _target setVehicleAmmo 1;private _s=[getPosATL _target]call ACW_fnc_warNearest;_s set["stock",((_s get "stock")+40)min 750];
 [0,1,0]call ACW_fnc_warChange;
 if(_helped)then{
  ACW_war set["reputation",((ACW_war getOrDefault["reputation",0])+8)min 100];
  { _x setSkill((skill _x+0.05)min 0.95); }forEach crew _target;
  _target setVariable["ACW_siteReadiness",((_target getVariable["ACW_siteReadiness",0])+10)min 100,true];
  if(_c get "mode"=="delivery")then{_truck setVariable["ACW_owned",true,true];ACW_assets pushBackUnique _truck;};
 };
 [getPosATL _target,10,"Доставка ракет ЗРК"]call ACW_fnc_warActivity;
};
_truck setVariable["ACW_samCargo",0,true];
if(count ACW_active>0 && {ACW_active get "id"==_c get "id"})then{[_helped,_reason+(if(_helped)then{" Репутация +8, готовность позиции +10, расчёт опытнее."}else{if(_success)then{" Колонна справилась самостоятельно; награда за участие не начислена."}else{""}})]call ACW_fnc_finish;};
[ _reason+(if(_helped)then{" Помощь игрока укрепила позицию ПВО и доверие штаба."}else{""}),true]call ACW_fnc_warLog;
[_c get "objects",_c get "groups"]spawn{params["_objects","_groups"];private _retire=time+900;sleep 120;waitUntil{sleep 20;time>_retire || {(_objects findIf{!isNull _x && {_x distance2D player<1000}})<0}};[_objects,_groups]call ACW_fnc_warCleanup;};
true
