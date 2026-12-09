/* Draw distance follows what the player is doing. Called from the two-second loop on the host.

   The server sets the distances (ACW_warConfig): on foot and in ground vehicles viewGround, in aircraft viewAir (the maximum).
   The player's own video settings no longer limit them; they come back only when the scene is switched off below.
   On foot and in ground vehicles objects are drawn closer: the host renders the scene and simulates the war
   in one process, and the object distance is the largest single cost of a frame. Nothing is removed from the
   war: radar and missile sensors of this build do not depend on the draw distance (ACW Sensors / Guidance).

   Limits come from ACW_warConfig (viewGround, objectsGround, viewZeus, objectsZeus).
   Switch off in the debug console: ACW_viewAuto=false;  (the player's own distances come back at once). */
if(!hasInterface)exitWith{};
if(isNil "ACW_viewAuto")then{ACW_viewAuto=true;};
if(isNil "ACW_viewBase")then{ACW_viewBase=[viewDistance,getObjectViewDistance select 0];ACW_viewSet=[];ACW_viewMode="";ACW_viewAirUntil=0;ACW_viewScale=1;ACW_viewFps=[];ACW_viewScaleAt=0;};
// A distance that differs from the one set here was chosen by the player in the video options: it is the new ceiling.
if(count ACW_viewSet==2 && {abs(viewDistance-(ACW_viewSet select 0))>1 || {abs((getObjectViewDistance select 0)-(ACW_viewSet select 1))>1}})then{
 ACW_viewBase=[viewDistance,getObjectViewDistance select 0];ACW_viewSet=[];ACW_viewMode="";
};
if(!ACW_viewAuto)exitWith{
 if(count ACW_viewSet==2)then{setViewDistance(ACW_viewBase select 0);setObjectViewDistance(ACW_viewBase select 1);ACW_viewSet=[];ACW_viewMode="";};
};
private _seat=vehicle player;private _eye=cameraOn;
private _flying={params["_v"];_v isKindOf "Air" && {(getPosATL _v select 2)>15 || {speed _v>90}}};
// The camera of a connected drone counts as well as the player's own aircraft.
if([_seat]call _flying || {!isNull _eye && {_eye!=_seat} && {[_eye]call _flying}})then{ACW_viewAirUntil=time+25;};
private _mode=if(time<ACW_viewAirUntil)then{"air"}else{if(!isNull findDisplay 312)then{"zeus"}else{"ground"}};
// On the ground the object distance also gives way to the frame rate, in small steps and not more often than every 20 s.
if(_mode=="ground")then{
 ACW_viewFps pushBack diag_fps;if(count ACW_viewFps>10)then{ACW_viewFps deleteAt 0;};
 if(count ACW_viewFps==10 && {time>ACW_viewScaleAt})then{
  private _sum=0;{_sum=_sum+_x;}forEach ACW_viewFps;private _fps=_sum/10;
  private _old=ACW_viewScale;
  if(_fps<24)then{ACW_viewScale=(ACW_viewScale-0.12)max 0.64;};
  if(_fps>45)then{ACW_viewScale=(ACW_viewScale+0.12)min 1;};
  if(ACW_viewScale!=_old)then{ACW_viewScaleAt=time+20;ACW_viewFps=[];ACW_viewMode="";};
 };
}else{ACW_viewFps=[];};
if(_mode==ACW_viewMode)exitWith{};
ACW_viewMode=_mode;
private _base=ACW_viewBase;
private _want=switch _mode do{
 case "air":{[ACW_warConfig getOrDefault["viewAir",10000],ACW_warConfig getOrDefault["objectsAir",10000]]};
 case "zeus":{[(_base select 0)min(ACW_warConfig getOrDefault["viewZeus",7000]),(_base select 1)min(ACW_warConfig getOrDefault["objectsZeus",3500])]};
 default{[ACW_warConfig getOrDefault["viewGround",7000],(ACW_warConfig getOrDefault["objectsGround",2400])*ACW_viewScale]};
};
_want=[round(_want select 0),round(_want select 1)];
setViewDistance(_want select 0);setObjectViewDistance(_want select 1);
ACW_viewSet=[viewDistance,getObjectViewDistance select 0];
diag_log format["[ACW][VIEW] %1: view %2 m, objects %3 m (player's own %4 / %5, scale %6)",_mode,_want select 0,_want select 1,round(_base select 0),round(_base select 1),ACW_viewScale];
