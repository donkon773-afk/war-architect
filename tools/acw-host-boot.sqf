/* QA-only unscheduled menu driver. Embedded as codepoints in this owned process's -init. */
disableSerialization;
diag_log format ["[ACW][HOSTBOOT] INIT mp=%1 server=%2 interface=%3 displays=%4",isMultiplayer,isServer,hasInterface,allDisplays apply {ctrlIDD _x}];
uiNamespace setVariable ["ACW_hostBootNext",0];
uiNamespace setVariable ["ACW_hostBootStarted",diag_tickTime];
uiNamespace setVariable ["ACW_hostBootTick",{
 disableSerialization;
 if (diag_tickTime < uiNamespace getVariable ["ACW_hostBootNext",0]) exitWith {};
 uiNamespace setVariable ["ACW_hostBootNext",diag_tickTime+1];
 if (!isNull findDisplay 46) exitWith {
  {private _c=_x displayCtrl 89999;if(!isNull _c)then{ctrlDelete _c;};}forEach allDisplays;
  diag_log "[ACW][HOSTBOOT] MISSION_DISPLAY";
 };
 if (diag_tickTime > (uiNamespace getVariable ["ACW_hostBootStarted",0])+150) exitWith {
  {private _c=_x displayCtrl 89999;if(!isNull _c)then{ctrlDelete _c;};}forEach allDisplays;
  diag_log "[ACW][HOSTBOOT] MENU_TIMEOUT";
 };
 {
  private _d=_x;
  if (ctrlIDD _d!=101 && {isNull (_d displayCtrl 89999)}) then {
   private _timer=_d ctrlCreate ["RscMapControl",89999];
   _timer ctrlSetPosition [safezoneX,safezoneY,0.002,0.002];_timer ctrlCommit 0;
   _timer ctrlAddEventHandler ["Draw",{call (uiNamespace getVariable "ACW_hostBootTick");}];
  };
  private _snapshot=(allControls _d) select {ctrlIDC _x!=89999};
  private _key=str (_snapshot apply {[ctrlIDC _x,ctrlType _x,ctrlText _x]});
  if (_key!=(_d getVariable ["ACW_hostBootSnapshot",""])) then {
   _d setVariable ["ACW_hostBootSnapshot",_key];
   diag_log format ["[ACW][HOSTBOOT] DISPLAY %1 CONTROLS %2",ctrlIDD _d,_key];
   {private _l=_x;if(ctrlType _l in [4,5,42])then{private _rows=[];for "_i" from 0 to ((lbSize _l-1)min 80)do{_rows pushBack[_i,_l lbText _i,_l lbData _i,_l lbValue _i];};diag_log format["[ACW][HOSTBOOT] LIST %1/%2 %3",ctrlIDD _d,ctrlIDC _l,_rows];};}forEach _snapshot;
  };
  // Only dismiss the already identified unrelated mission's missing-include warning.
  private _warning=toLower (_snapshot apply {ctrlText _x} joinString " ");
  if (_warning find "master.hpp">=0 && {_warning find "antistasi">=0 || {_warning find "wa_awx_">=0}} && {!(_d getVariable ["ACW_bootAck",false])}) then {
   private _ok=_d displayCtrl 1;
   if(!isNull _ok && {ctrlEnabled _ok})then{_d setVariable["ACW_bootAck",true];diag_log "[ACW][HOSTBOOT] ACK_UNRELATED_INCLUDE_WARNING";_ok ctrlActivate true;};
  };
  if (ctrlIDD _d==17) then {
   private _maps=_d displayCtrl 101;private _missions=_d displayCtrl 102;
   private _map=-1;for "_i" from 0 to (lbSize _maps-1)do{if(toLower(_maps lbData _i)=="australia" || {toLower(_maps lbText _i)=="australia"})exitWith{_map=_i;};};
   if(_map>=0 && {lbCurSel _maps!=_map})then{_maps lbSetCurSel _map;diag_log "[ACW][HOSTBOOT] SELECT_AUSTRALIA";};
   private _mission=-1;for "_i" from 0 to(lbSize _missions-1)do{if((toLower(_missions lbData _i))find"acw_host_qa">=0 || {(toLower(_missions lbText _i))find"acw host qa isolated">=0})exitWith{_mission=_i;};};
   if(_mission>=0)then{
    if(lbCurSel _missions!=_mission)then{_missions lbSetCurSel _mission;_d setVariable["ACW_bootMissionSelected",diag_tickTime];diag_log "[ACW][HOSTBOOT] SELECT_QA_MISSION";}else{
     if(diag_tickTime>(_d getVariable["ACW_bootMissionSelected",0])+2 && {!(_d getVariable["ACW_bootContinued",false])} && {ctrlEnabled(_d displayCtrl 1)})then{
      _d setVariable["ACW_bootContinued",true];diag_log "[ACW][HOSTBOOT] ACTIVATE_MISSION_CONTINUE";(_d displayCtrl 1)ctrlActivate true;
     };
    };
   };
  };
  if (ctrlIDD _d in [20,52,70] && {!(_d getVariable["ACW_bootContinued",false])} && {ctrlEnabled(_d displayCtrl 1)})then{
   _d setVariable["ACW_bootContinued",true];diag_log format["[ACW][HOSTBOOT] ACTIVATE_LOBBY_CONTINUE %1",ctrlIDD _d];(_d displayCtrl 1)ctrlActivate true;
  };
 }forEach allDisplays;
 if (uiNamespace getVariable ["ACW_hostBootServerCommand",false] && {isServer} && {diag_tickTime>(uiNamespace getVariable["ACW_hostBootStarted",0])+10})then{
  uiNamespace setVariable["ACW_hostBootServerCommand",false];
  diag_log format["[ACW][HOSTBOOT] SERVER_COMMAND %1",serverCommand "#mission ACW_Host_QA.australia"];
 };
}];
call (uiNamespace getVariable "ACW_hostBootTick");
