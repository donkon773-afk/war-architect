if (!hasInterface) exitWith {};
waitUntil {sleep 0.2; !isNil "LF_ready" || {!isNil "LF_setupError" && {LF_setupError != ""}}};
if (!isNil "LF_setupError" && {LF_setupError != ""}) exitWith {hint LF_setupError;};
"LF_HUD" cutRsc ["LF_HUD","PLAIN"];
LF_radioQueue = missionNamespace getVariable ["LF_radioQueue",[]];
LF_radioUntil = -1; LF_radioText = "";
private _actionTargets = [];
private _initialised = false;
while {true} do {
 private _display = uiNamespace getVariable ["LF_hudDisplay",displayNull];
 if (!isNull _display) then {
  private _remaining = if (LF_stage isEqualTo 5) then {(missionNamespace getVariable ["LF_departureAt",time])-time} else {-1};
  private _seconds = floor (_remaining mod 60);
  private _timer = if (_remaining >= 0) then {format [" | Вылет: %1:%2%3",floor (_remaining/60),if (_seconds < 10) then {"0"} else {""},_seconds]} else {""};
  (_display displayCtrl 1100) ctrlSetStructuredText parseText format ["<t size='0.9' color='#e2b260'>ДАРВИН · ПОСЛЕДНИЙ ВЫЛЕТ</t><br/><t size='0.85'>%1%2 | На борту: %3/5</t><br/><t size='0.7' color='#b6c3c9'>%4</t>",LF_stageNames # ((missionNamespace getVariable ["LF_stage",0]) min 6),_timer,missionNamespace getVariable ["LF_loaded",0],missionNamespace getVariable ["LF_llmStatus",""]];
  if (time >= LF_radioUntil && {count LF_radioQueue > 0}) then {
   private _line = LF_radioQueue deleteAt 0;
   _line params ["_speaker","_text","_sound","_channel"];
   private _colour = if (_channel isEqualTo "ENEMY") then {"#edaa8c"} else {"#99cde5"};
   LF_radioText = format ["<t color='%1' size='0.95'>%2</t><br/><t size='1'>%3</t>",_colour,_speaker,_text];
   private _duration = getNumber (missionConfigFile >> "CfgSounds" >> _sound >> "LF_duration");
   LF_radioUntil = time + ((_duration+1) max (5 max (count _text/18)) min 27);
   if (_sound != "") then {playSound _sound;};
   systemChat format ["[%1] %2",_speaker,_text];
  };
  (_display displayCtrl 1101) ctrlSetStructuredText parseText (if (time < LF_radioUntil) then {LF_radioText} else {""});
 };
 private _targets = (missionNamespace getVariable ["LF_wounded",[]]) + [LF_intel,LF_medical,LF_mortar,LF_transport,LF_baseAmmo];
 {
  private _object = _x;
  if (!isNull _object && {!(_object in _actionTargets)}) then {
   _actionTargets pushBack _object;
   if (_object getVariable ["LF_wounded",false]) then {_object addAction ["<t color='#99eeaa'>Стабилизировать и эвакуировать раненого</t>",LF_fnc_clientAction,["RESCUE",7],6,true,true,"","alive _target && {!(_target getVariable ['LF_rescued',false])}",4];};
   if (_object isEqualTo LF_intel) then {_object addAction ["<t color='#ffdd88'>Изучить приказы ВМС НОАК</t>",LF_fnc_clientAction,["INTEL",5],6,true,true,"","(missionNamespace getVariable ['LF_stage',0]) == 2 && {!(missionNamespace getVariable ['LF_intelRead',false])}",4];};
   if (_object isEqualTo LF_medical) then {
    _object addAction ["Колонна: короткий путь через заслон",LF_fnc_clientAction,["ROUTE_SHORT",1],5,true,true,"","(missionNamespace getVariable ['LF_stage',0]) == 3 && {alive _target}",6];
    _object addAction ["Колонна: восточный обход",LF_fnc_clientAction,["ROUTE_LONG",1],5,true,true,"","(missionNamespace getVariable ['LF_stage',0]) == 3 && {alive _target}",6];
   };
   if (_object isEqualTo LF_mortar) then {_object addAction ["Вывести из строя миномёт",LF_fnc_clientAction,["MORTAR",8],5,true,true,"","alive _target && {(missionNamespace getVariable ['LF_stage',0]) >= 4}",4];};
   if (_object getVariable ["LF_service",false]) then {
    _object addAction ["Полевой ремонт транспорта",LF_fnc_clientAction,["REPAIR",12],2,true,true,"","alive _target && {_target isKindOf 'LandVehicle'}",5];
    if (_object isEqualTo LF_baseAmmo) then {_object addAction ["Пополнить боекомплект",{
     private _mags = getArray (configFile >> "CfgWeapons" >> primaryWeapon player >> "magazines");
     if (count _mags > 0) then {for "_i" from 1 to 6 do {player addMagazine (_mags # 0);};};
     for "_i" from 1 to 3 do {player addItem "FirstAidKit";};
    },nil,2,true,true,"","true",4];};
   };
  };
 } forEach _targets;
 if (!_initialised) then {
  _initialised = true;
  private _doc = createMarkerLocal ["LF_documents",getPosATL LF_intel];
  _doc setMarkerTypeLocal "mil_unknown"; _doc setMarkerColorLocal "ColorYellow"; _doc setMarkerTextLocal "Документы командного пункта";
  diag_log "[LF CLIENT READY] HUD, radio queue and interaction actions installed";
 };
 sleep 0.4;
};
