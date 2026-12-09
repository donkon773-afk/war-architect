disableSerialization;

 private _lastPlayer=objNull;
 while {true} do {
  if (player!=_lastPlayer) then {
   _lastPlayer=player;
   // The module handed its scope to the body the player started in; a new body after respawn needs it again.
   if (!isNil "ACW_hc") then {ACW_hc synchronizeObjectsAdd [player,ACW_hcSub];player setVariable ["BIS_HC_scope",ACW_hc,true];};
  };
  // Bought squads: the High Command link is repaired on every pass (respawn, load, anything else), and a
  // waypoint that did not come from the HQ tab is treated as a native High Command or Zeus order.
  {
   private _g=_x;
   if (!isNull _g) then {
    if (!(_g in hcAllGroups player)) then {
     private _was=hcLeader _g;
     if (!isNull _was && {_was!=player}) then {_was hcRemoveGroup _g;};
     player hcSetGroup [_g];_g setVariable ["ACW_commander",player,true];
    };
    if (local _g) then {
     private _n=count waypoints _g;
     private _sig=[_n,if (_n>0) then {waypointPosition [_g,_n-1]} else {[]}];
     private _old=_g getVariable ["ACW_wpSig",[]];
     if !(_sig isEqualTo _old) then {
      _g setVariable ["ACW_wpSig",_sig];
      if (count _old>0 && {_n>0} && {(_g getVariable ["ACW_order",""]) in ["HOLD","HC"]}) then {
       {_x enableAI "PATH";_x enableAI "MOVE";_x forceSpeed -1;_x setUnitPos "AUTO";_x doFollow leader _g;} forEach (units _g select {alive _x});
       _g setVariable ["ACW_order","HC",true];
       systemChat format ["%1: приказ High Command принят",groupId _g];
      };
     };
    };
   };
  } forEach (missionNamespace getVariable ["ACW_groups",[]]);
  [player]call ACW_fnc_playerActions;
  // Draw distance for what the player is doing now: closer on the ground, the player's own setting in the air.
  if(!isNil "ACW_warConfig")then{[]call ACW_fnc_viewDistance;};
  if(missionNamespace getVariable["ACW_ready",false] && {!(missionNamespace getVariable["ACW_persistenceBusy",false])})then{
   // The original population layer never deletes a group: after ~18 minutes the civilian side
   // reached the engine limit of 288 groups and nothing new could spawn. Remove groups that have
   // been empty for 45 s (never the player's own groups).
   if(isServer && {time>(missionNamespace getVariable["ACW_groupSweepAt",0])})then{
    ACW_groupSweepAt=time+30;
    private _removed=0;
    {
     if(local _x)then{
      if(count units _x==0)then{
       private _since=_x getVariable["ACW_emptySince",-1];
       if(_since<0)then{_x setVariable["ACW_emptySince",time];}else{
        if(time-_since>45 && {!(_x in ACW_groups)} && {_x!=(missionNamespace getVariable["GROUP_PLAYERS",grpNull])} && {_x!=group player})then{deleteGroup _x;_removed=_removed+1;};
       };
      }else{
       if((_x getVariable["ACW_emptySince",-1])>=0)then{_x setVariable["ACW_emptySince",-1];};
      };
     };
    }forEach allGroups;
    ACW_groupsRemoved=(missionNamespace getVariable["ACW_groupsRemoved",0])+_removed;
   };
   private _p0=diag_tickTime;
   [] call ACW_fnc_tick;
   private _p1=diag_tickTime;
   [] call ACW_fnc_airNetwork;
   private _p2=diag_tickTime;
   [] call ACW_fnc_campaignTick;
   private _p3=diag_tickTime;
   if(isNil "ACW_perf")then{ACW_perf=[0,0,0,0,0,time+60];};
   ACW_perf set[0,(ACW_perf select 0)+1];
   ACW_perf set[1,(ACW_perf select 1)+(_p1-_p0)];ACW_perf set[2,(ACW_perf select 2)+(_p2-_p1)];ACW_perf set[3,(ACW_perf select 3)+(_p3-_p2)];
   ACW_perf set[4,(ACW_perf select 4)max(_p3-_p0)];
   if(time>(ACW_perf select 5))then{
    private _n=(ACW_perf select 0)max 1;
    diag_log format["[ACW][PERF] fps=%1 min=%2 units=%3 groups=%4 vehicles=%5 scripts=%6 | per pass ms: tick=%7 air=%8 campaign=%9 worst=%10 | empty groups removed=%11 civ groups=%12",round diag_fps,round diag_fpsMin,count allUnits,count allGroups,count vehicles,diag_activeScripts,round(1000*(ACW_perf select 1)/_n),round(1000*(ACW_perf select 2)/_n),round(1000*(ACW_perf select 3)/_n),round(1000*(ACW_perf select 4)),missionNamespace getVariable["ACW_groupsRemoved",0],{side _x==civilian}count allGroups];
    ACW_perf=[0,0,0,0,0,time+60];
   };
  };
  if (!isNull (uiNamespace getVariable ["ACW_display",displayNull])) then {[]call ACW_fnc_refreshUI;};
  sleep 2;
 };
