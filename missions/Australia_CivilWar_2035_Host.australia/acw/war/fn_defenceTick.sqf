/* Allied headquarters builds missile defence at exposed sites. The reaction to missiles in flight lives in
   fn_defenceIntercept, which runs from its own fast loop. */
private _friendly=vehicles select{alive _x && {_x isKindOf "LandVehicle"} && {(crew _x findIf{alive _x && {side group _x==SIDE_FRIENDLY}})>=0}};
private _radars=_friendly select{([typeOf _x]call ACW_fnc_defenceProfile)select 0=="radar" && {damage _x<0.8} && {isVehicleRadarOn _x}};
private _systems=_friendly select{([typeOf _x]call ACW_fnc_defenceProfile)select 0=="sam"};
// At most eight autonomous installations. One deployment per pass; the next pass comes after two minutes
// when something was built (a site usually needs both a launcher and a radar), otherwise after four.
if(time>=(ACW_war getOrDefault["nextDefence",600]) && {!ACW_victory})then{
 ACW_war set["nextDefence",time+240];
 private _owned=(ACW_war get "friendlyDefence")select{alive _x && {!(_x isKindOf "CAManBase")} && {!(_x getVariable["ACW_owned",false])}};
 private _sites=(ACW_war getOrDefault["exposure",[]])select{private _s=[_x get "pos"]call ACW_fnc_warNearest;_x get "detected" && {_s get "owner"==0} && {_x get "risk">=30 || {(_x get "id")select[0,7]=="SECTOR_" && {((ACW_war get "sectors")findIf{_x get "owner"==1 && {_x get "id"in(_s get "neighbors")}})>=0}}}};
 if(count _owned<8 && {count _sites>0})then{
  // What each site still lacks. The launcher comes before the radar: a radar alone cannot stop a missile
  // (the raid of 2026-11-14 met a radar and no launcher), while a launcher alone still covers part of its range.
  private _needs=[];
  {
   private _pos=_x get "pos";
   private _kind=if((_systems findIf{_x distance2D _pos<2500})<0)then{"SAM3"}else{if((_radars findIf{_x distance2D _pos<8000})<0)then{"RADAR"}else{""}};
   if(_kind!="")then{_needs pushBack[_x,_kind];};
  }forEach _sites;
  if(count _needs>0)then{
   // The most exposed site first (it was a random one).
   private _pick=_needs select 0;
   {if(((_x select 0)get "risk")>((_pick select 0)get "risk"))then{_pick=_x;};}forEach _needs;
   _pick params["_site","_kind"];
   if([_kind,_site get "pos",true]call ACW_fnc_defenceBuild)then{ACW_war set["nextDefence",time+120];};
  };
 };
};
