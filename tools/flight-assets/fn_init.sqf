/* Owner-local speed controller; pilot actions and status remain local to the pilot. */
if (missionNamespace getVariable ["NeroFlight_started",false]) exitWith {};
NeroFlight_started=true;
[] spawn {
 private _vehicles=[];private _scan=-10;private _last=diag_tickTime;
 while {true} do {
  private _now=diag_tickTime;private _dt=(_now-_last) max .01 min .25;_last=_now;
  if (_now-_scan>2) then {_scan=_now;_vehicles=vehicles select {_x isKindOf "Plane" && {alive _x} && {getText(configFile >> "CfgNeroFlight" >> typeOf _x >> "model")!=""}};};
  {
   private _v=_x;private _cfg=configFile >> "CfgNeroFlight" >> typeOf _v;
   private _cruise=getNumber(_cfg >> "cruise");private _top=getNumber(_cfg >> "maximum");private _dry=getNumber(_cfg >> "dryMaximum");private _hasAB=getNumber(_cfg >> "afterburner")==1;
   // Dry-power ceiling of an afterburning jet. Most profiles carry dryMaximum equal to cruise (no published figure),
   // which made the maximum mode a no-op; use a quarter of the cruise-to-top span instead.
   private _dryLimit=if (_dry>_cruise) then {_dry} else {if (_cruise>0 && {_top>_cruise}) then {_cruise+.25*(_top-_cruise)} else {0}};
   if (local _v && {alive _v}) then {
    private _pilot=driver _v;private _owner=_v getVariable ["NeroFlight_owner",-1];
    if (_owner!=clientOwner) then {_v setVariable ["NeroFlight_owner",clientOwner];_v setVariable ["NeroFlight_previousSpeed",vectorMagnitude velocity _v];_v setVariable ["NeroFlight_previousFuel",fuel _v];};
    private _boost=_v getVariable ["NeroFlight_boost",false];private _maximum=_v getVariable ["NeroFlight_supercruise",false];
    private _phase=_v animationPhase "ab_switch";private _oldPhase=_v getVariable ["NeroFlight_nativePhase",0];
    if (abs(_phase-_oldPhase)>.1 && {isPlayer _pilot} && {_hasAB}) then {
     if (_phase>.1 && {!_boost} && {serverTime>=(_v getVariable ["NeroFlight_abReadyAt",0])}) then {_boost=true;_v setVariable ["NeroFlight_boost",true,true];_v setVariable ["NeroFlight_abUntil",serverTime+30,true];_v setVariable ["NeroFlight_abReadyAt",serverTime+75,true];};
     if (_phase<=.1 && {_boost}) then {_boost=false;_v setVariable ["NeroFlight_boost",false,true];_v setVariable ["NeroFlight_abUntil",0,true];_v setVariable ["NeroFlight_abReadyAt",serverTime+45,true];};
    };
    _v setVariable ["NeroFlight_nativePhase",_phase];
    if (_boost && {serverTime>=(_v getVariable ["NeroFlight_abUntil",serverTime+30])}) then {_boost=false;_v setVariable ["NeroFlight_boost",false,true];_v setVariable ["NeroFlight_abReadyAt",serverTime+45,true];_v animate ["ab_switch",0];};
    private _uav=UAVControl _v;private _remote=count _uav>0 && {!isNull (_uav#0)};
    private _playerCrew=(crew _v) findIf {isPlayer _x || {!isNull remoteControlled _x} || {(_x getVariable ["bis_fnc_moduleRemoteControl_owner",objNull]) in allPlayers}}>=0;
    if (alive _pilot && {!isPlayer _pilot} && {!_remote} && {!_playerCrew}) then {
     private _target=assignedTarget _pilot;private _combat=alive _target && {_v distance _target<15000} && {fuel _v>.3} && {!isTouchingGround _v};
     if (!_combat && {_boost}) then {_boost=false;_v setVariable ["NeroFlight_boost",false,true];_v setVariable ["NeroFlight_abReadyAt",serverTime+45,true];_v animate ["ab_switch",0];};
     if (_combat && {!_boost} && {_hasAB} && {serverTime>=(_v getVariable ["NeroFlight_abReadyAt",0])}) then {_boost=true;_v setVariable ["NeroFlight_boost",true,true];_v setVariable ["NeroFlight_abUntil",serverTime+30,true];_v setVariable ["NeroFlight_abReadyAt",serverTime+75,true];};
     _maximum=_combat && {_top>0} && {!_hasAB || {_dryLimit>0}};_v setVariable ["NeroFlight_supercruise",_maximum,true];
    };
    if (!isEngineOn _v || {fuel _v<=0}) then {if (_boost) then {_boost=false;_v setVariable ["NeroFlight_boost",false,true];_v setVariable ["NeroFlight_abReadyAt",serverTime+45,true];_v animate ["ab_switch",0];};};
    private _normalLimit=if (_hasAB) then {_dryLimit} else {_top};
    private _limit=if (_boost) then {_top} else {if (_maximum) then {_normalLimit} else {_cruise}};
    if (_hasAB && {_boost}) then {private _height=(getPosASL _v)#2;private _sea=getNumber(_cfg >> "seaMaximum");if (_sea<=0) then {_sea=_top min 1400;};private _maxAltitude=getNumber(_cfg >> "maximumAltitude");if (_maxAltitude<=0) then {_maxAltitude=11000;};_limit=_sea+(_top-_sea)*((_height/_maxAltitude) max 0 min 1);};
    private _velocity=velocity _v;private _speed=vectorMagnitude _velocity;
    private _power=if (isPlayer _pilot && {hasInterface} && {_pilot==player}) then {airplaneThrottle _v} else {if (alive _pilot) then {1} else {0}};
    private _base=_v getVariable ["NeroFlight_baseBurn",.000025];private _priorFuel=_v getVariable ["NeroFlight_previousFuel",fuel _v];private _used=(_priorFuel-fuel _v) max 0;
    if (_speed*3.6<=_cruise && {_used>0} && {_used<.01}) then {_base=.98*_base+.02*(_used/_dt);_v setVariable ["NeroFlight_baseBurn",_base];};
    private _factor=if (_boost) then {4} else {if (_maximum && {_speed*3.6>_cruise}) then {2} else {1}};
    private _result=[_speed,_v getVariable ["NeroFlight_previousSpeed",_speed],_dt,_cruise,_limit,_boost || {_maximum},_power,isEngineOn _v,!isTouchingGround _v && {alive _pilot},fuel _v,_base,_used,_factor] call NeroFlight_fnc_step;
    _result params ["_extra","_brake","_burn","_fuelFactor"];
    if (_extra>0 && {_speed>50} && {(vectorNormalized _velocity) vectorDotProduct vectorDir _v>.8} && {abs((vectorDir _v)#2)<.5}) then {_velocity=_velocity vectorAdd ((vectorDir _v) vectorMultiply _extra);};
     if (_brake>0 && {_speed>0}) then {_velocity=_velocity vectorMultiply ((_speed-_brake)/_speed);};
     private _turnScale=getNumber(_cfg >> "turnCompensation");private _previousDirection=_v getVariable ["NeroFlight_previousDirection",vectorDir _v];private _headingChange=1-((_previousDirection vectorDotProduct (vectorDir _v)) max -1 min 1);private _priorSpeed=_v getVariable ["NeroFlight_previousSpeed",_speed];
     private _turnBoost=if (_turnScale>0 && {_headingChange>.0015} && {_speed>80} && {isEngineOn _v} && {!isTouchingGround _v}) then {((_priorSpeed-vectorMagnitude _velocity) max 0)*.5 min .3} else {0};
     if (_turnBoost>0) then {_velocity=_velocity vectorAdd ((vectorDir _v) vectorMultiply _turnBoost);};
     _v setVariable ["NeroFlight_previousDirection",vectorDir _v];
     if (_extra>0 || {_brake>0} || {_turnBoost>0}) then {_v setVelocity _velocity;};
    if (_burn>0) then {_v setFuel ((fuel _v-_burn) max 0);};
    _v setVariable ["NeroFlight_previousFuel",fuel _v];_v setVariable ["NeroFlight_previousSpeed",vectorMagnitude _velocity];
   };
  } forEach _vehicles;
  sleep .05;
 };
};
if (hasInterface) then {[] spawn {
 disableSerialization;private _lastVehicle=objNull;private _actions=[];private _display=displayNull;private _label=controlNull;
 while {true} do {
  private _v=vehicle player;private _cfg=configFile >> "CfgNeroFlight" >> typeOf _v;
  private _valid=alive player && {driver _v==player} && {_v isKindOf "Plane"} && {getText(_cfg >> "model")!=""};
  if (!_valid) then {_v=objNull;};
  if (_v!=_lastVehicle) then {
   if (!isNull _lastVehicle) then {{_lastVehicle removeAction _x;} forEach _actions;};_actions=[];_lastVehicle=_v;
   if (!isNull _v) then {
    private _ab=getNumber(_cfg >> "afterburner")==1;
    private _cruiseKmh=getNumber(_cfg >> "cruise");private _topKmh=getNumber(_cfg >> "maximum");private _dryKmh=getNumber(_cfg >> "dryMaximum");
    private _hasMaximum=_topKmh>0 && {!_ab || {_dryKmh>_cruiseKmh} || {_cruiseKmh>0 && {_topKmh>_cruiseKmh}}};
    if (_hasMaximum) then {_actions pushBack (_v addAction ["NeroAI: максимальная скорость",{params ["_v","_caller"];if (driver _v==_caller && {local _v}) then {_v setVariable ["NeroFlight_supercruise",true,true];_v animate ["ab_switch",0];};},nil,1.5,false,true,"","driver _target==_this && {!(_target getVariable ['NeroFlight_supercruise',false])}"]);};
    _actions pushBack (_v addAction ["NeroAI: крейсерский режим",{params ["_v","_caller"];if (driver _v==_caller && {local _v}) then {_v setVariable ["NeroFlight_boost",false,true];_v setVariable ["NeroFlight_supercruise",false,true];_v setVariable ["NeroFlight_abUntil",0,true];_v setVariable ["NeroFlight_abReadyAt",serverTime+45,true];_v animate ["ab_switch",0];};},nil,1.5,false,true,"","driver _target==_this && {(_target getVariable ['NeroFlight_boost',false]) || {_target getVariable ['NeroFlight_supercruise',false]}}"]);
    if (_ab && {getNumber(_cfg >> "maximum")>0}) then {_actions pushBack (_v addAction ["NeroAI: форсаж 30 с",{params ["_v","_caller"];if (driver _v==_caller && {local _v} && {fuel _v>0} && {serverTime>=(_v getVariable ["NeroFlight_abReadyAt",0])}) then {_v setVariable ["NeroFlight_boost",true,true];_v setVariable ["NeroFlight_abUntil",serverTime+30,true];_v setVariable ["NeroFlight_abReadyAt",serverTime+75,true];_v animate ["ab_switch",1];};},nil,1.5,false,true,"","driver _target==_this && {!(_target getVariable ['NeroFlight_boost',false])} && {serverTime>=(_target getVariable ['NeroFlight_abReadyAt',0])}"]);
     if (_dryKmh>_cruiseKmh) then {_actions pushBack (_v addAction ["NeroAI: сверхзвуковой режим",{params ["_v","_caller"];if (driver _v==_caller && {local _v}) then {_v setVariable ["NeroFlight_boost",false,true];_v setVariable ["NeroFlight_supercruise",true,true];_v animate ["ab_switch",0];};},nil,1.5,false,true,"","driver _target==_this && {!(_target getVariable ['NeroFlight_supercruise',false])} && {!(_target getVariable ['NeroFlight_boost',false])}"]);};
    };
   };
  };
  if (isNull _display) then {_display=findDisplay 46;if (!isNull _display) then {_label=_display ctrlCreate ["RscStructuredText",-1];_label ctrlSetPosition [safeZoneX+safeZoneW*.37,safeZoneY+safeZoneH*.035,safeZoneW*.26,safeZoneH*.04];_label ctrlCommit 0;};};
  if (!isNull _label) then {_label ctrlShow (!isNull _v);if (!isNull _v) then {
   private _boost=_v getVariable ["NeroFlight_boost",false];private _maximum=_v getVariable ["NeroFlight_supercruise",false];private _ab=getNumber(_cfg >> "afterburner")==1;
   private _mode=if (_boost) then {"ФОРСАЖ"} else {if (_maximum) then {"МАКСИМУМ"} else {if (getNumber(_cfg >> "cruise")>0) then {"КРЕЙСЕРСКИЙ"} else {"ШТАТНЫЙ"}}};
   private _remaining=if (_boost) then {((_v getVariable ["NeroFlight_abUntil",serverTime])-serverTime) max 0} else {((_v getVariable ["NeroFlight_abReadyAt",0])-serverTime) max 0};
   private _abStatus=if (_ab) then {if (_boost) then {format [" · %1 с",ceil _remaining]} else {if (_remaining>0) then {format [" · форсаж через %1 с",ceil _remaining]} else {" · форсаж готов"}}} else {""};
   private _cruiseText=if (getNumber(_cfg >> "cruise")>0) then {str round(getNumber(_cfg >> "cruise"))} else {"штатный"};
   _label ctrlSetStructuredText parseText format ["<t align='center' size='0.85' color='%1'>%2 · %3 км/ч · крейс. %4%5</t>",if (_boost) then {"#ffae45"} else {"#a5dbef"},_mode,round(vectorMagnitude velocity _v*3.6),_cruiseText,_abStatus];
  };};
  sleep .2;
 };
};};
