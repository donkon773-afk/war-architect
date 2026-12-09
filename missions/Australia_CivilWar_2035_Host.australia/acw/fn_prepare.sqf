// UI-bearing scheduled scripts are deliberately restarted after native SP load.
addMissionEventHandler ["Loaded",{
 if(hasInterface && {isServer} && {missionNamespace getVariable["ACW_ready",false]})then{
  terminate(missionNamespace getVariable["ACW_loopHandle",scriptNull]);
  ACW_loopHandle=[]spawn ACW_fnc_loop;
  uiNamespace setVariable["ACW_display",displayNull];
  TALK_QUEUE=[];MESS_SHOWN=false;MESS_HEIGHT=0;
  diag_log "[ACW] Loaded: campaign/UI loop resumed without reinitializing campaign state.";
 };
}];
