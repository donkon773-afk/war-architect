disableSerialization;

 private _lastPlayer=objNull;
 while {true} do {
  [] call {
  disableSerialization;
  private _display=findDisplay 46;
  if (!isNull _display && {!(_display getVariable ["ACW_keyInstalled",false])}) then {
   _display setVariable ["ACW_keyInstalled",true];
   _display displayAddEventHandler ["KeyDown",{
    params ["_d","_key","_shift","_ctrl","_alt"];
    if (_key==60 && {!_shift && _ctrl && !_alt} && {!dialog} && {isNull findDisplay 312}) exitWith {[] call ACW_fnc_openUI;true}; false
   }];
  };
  };
  if (player!=_lastPlayer) then {
   _lastPlayer=player;
   if (!isNil "ACW_hc") then {ACW_hc synchronizeObjectsAdd [player,ACW_hcSub];};
   {player hcSetGroup [_x];_x setVariable ["ACW_commander",player];}forEach ACW_groups;
  };
  if (!((player getVariable ["ACW_hqAction",-1]) in actionIDs player)) then {
   private _id=player addAction ["<t color='#55D9BE'>Полевой штаб [Ctrl+F2]</t>",{[]call ACW_fnc_openUI},nil,2,false,true];
   player setVariable ["ACW_hqAction",_id];
  };
  private _recoveryId=player getVariable ["ACW_recoveryAction",-1];
  private _recoveryLabel="Восстановить удалённые сюжетные объекты";
  private _recoveryPresent=(_recoveryId in actionIDs player) && {((player actionParams _recoveryId) param [0,""])==_recoveryLabel};
  if (!_recoveryPresent) then {
   private _id=player addAction [_recoveryLabel,{[player,"RESTORE"]spawn ACW_fnc_campaignAction;},nil,1,true,true,"","alive _this && {({!(_x select 3) && {isNull (_x select 2)}} count (missionNamespace getVariable ['ACW_mainNodes',[]])) > 0}"];
   player setVariable ["ACW_recoveryAction",_id];
  };
  [] call ACW_fnc_tick;
  [] call ACW_fnc_campaignTick;
  if (!isNull (uiNamespace getVariable ["ACW_display",displayNull])) then {[]call ACW_fnc_refreshUI;};
  sleep 2;
 };
