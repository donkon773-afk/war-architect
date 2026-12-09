/* Native side tasks and new contracts share the same military state. Caller ensures once-only. */
params ["_type",["_position",[]],["_success",true]];
if(!isServer || {isNil "ACW_war"})exitWith{};
if(_type in["sam_delivery","sam_escort"])exitWith{if(_success)then{[0,0.5,30]call ACW_fnc_warChange;ACW_war set["completedOps",(ACW_war get "completedOps")+1];};};
if(!_success)exitWith{[0,-0.25,-10]call ACW_fnc_warChange;};
private _impact=switch _type do{
 case "hostage";case "rescue";case "csar":{[1.2,0.4,45]};
 case "ied";case "eod":{[0.8,0.5,40]};
 case "cache";case "destroy";case "destroyArmor";case "strike":{[0.4,1.8,60]};
 case "relief":{[1.6,1.2,50]};
 case "observe":{[0.6,0.9,45]};
 case "mortar";case "tank";case "sead":{[0.4,2,65]};
 case "tu22";case "tu95":{[0.7,3.5,100]};
 case "superiority";case "intercept":{[0.7,2.5,75]};
 case "delivery";case "airlift";case "escort":{[1.5,0.3,75]};
 case "warHvt";case "warSam";case "warRadar";case "warMlrs":{[0.1,0.2,20]};
 default {[0.5,0.7,35]};
};
[0,_impact select 0,_impact select 2]call ACW_fnc_warChange;[1,-(_impact select 1),-20]call ACW_fnc_warChange;
ACW_war set["completedOps",(ACW_war get "completedOps")+1];
if(count _position>=2)then{
 private _sector=[_position]call ACW_fnc_warNearest;
 if(count _sector>0 && {_sector get "owner"==0})then{_sector set["stock",((_sector get "stock")+30)min 750];};
};
[format["Задача повлияла на фронт: союзная боеспособность +%1%%, противник −%2%%, штаб +%3.",_impact select 0,_impact select 1,_impact select 2],true]call ACW_fnc_warLog;
