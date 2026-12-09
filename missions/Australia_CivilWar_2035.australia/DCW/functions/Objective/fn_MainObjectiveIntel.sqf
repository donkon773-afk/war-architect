/*
  Author: 
    Bidass

  Version:
    0.9.3

  Description:
    Spawn main objective intel.

  Parameters:
    0: OBJECT - unit

  Returns:
    BOOL - true 
*/

private _unit = _this;

if(!alive ENEMY_COMMANDER)exitWith {
    if (isServer) then { [GROUP_PLAYERS,150,false,leader GROUP_PLAYERS] call DCW_fnc_updateScore; };
    [_unit,"Командир уже устранён, но эти сведения помогут патрулям. +150 очков.",false] remoteExec ["DCW_fnc_talk"];
    true;
};
if(count COMMANDER_LAST_POS == 0) exitWith {[_unit,"Но я думаю, ты уже знаешь это...",false] remoteExec ["DCW_fnc_talk"];false;};

private _initPos = COMMANDER_LAST_POS call BIS_fnc_selectRandom;
COMMANDER_LAST_POS = COMMANDER_LAST_POS - [_initPos];

private _ratio = 0.8;
private _offset = 40;
private _distance = 350 + random 250;

//Get the marker random position
private _pos = [_initPos, _offset, (_distance - _offset) , 0, 0, 20, 0] call BIS_fnc_findSafePos;

deleteMarker "dcw_intel_c";
_marker = createMarker ["dcw_intel_c",_pos];
_marker setMarkerShape "ELLIPSE";
_marker setMarkerColor "ColorRed";
_marker setMarkerBrush "Border";
_marker setMarkerSize [_distance,_distance];
_marker setMarkerPos _pos;

private _nb = (2+round(random 2));
for "_j" from 1 to _nb do {
    if (_j > 1) then{
      _initPos = [["dcw_intel_c"],["water"]] call BIS_fnc_randomPos;
    };
    deleteMarker format["dcw_intel_q_%1",_j];
    _marker = createMarker [format["dcw_intel_q_%1",_j],_initPos];
    _marker setMarkerShape "ICON";
    _marker setMarkerColor "ColorRed";
    _marker setMarkerType "hd_unknown";
    _marker setMarkerPos _initPos;
};

//Unique ID added to the task id;
_taskId = "maintask";

[[_unit,_taskid,_pos],{
  params ["_unit","_taskid","_pos"];
  [_unit,"Я отметил тебе на карте, где по-моему, он находится..",true] call DCW_fnc_talk;
  {
    [_taskId, _x, [ "Исследуйте сектор, где находится враг\n возможно командир находится там","Исследуйте сектор","Исследуйте сектор"], _pos, "ASSIGNED", 1, true, true,""] remoteExec ["BIS_fnc_setTask" ,_x , true];
  } foreach ([] call DCW_fnc_allPlayers);
  [(leader GROUP_PLAYERS),"Спасибо, мы исследуем это место.",true] call DCW_fnc_talk;
  [(leader GROUP_PLAYERS),"Штаб, мы нашли информацию о возможном командире противника на последней позиции.",false] call DCW_fnc_talk;
  [HQ,"Понял ! Мы вышлем вам дополнительные силы, чтобы выполнить вашу задачу. Удачи вам ! Коней связи.",false] call DCW_fnc_talk;
 
}] remoteExec["spawn", GROUP_PLAYERS, false];

[GROUP_PLAYERS,250,false,(leader GROUP_PLAYERS)] call DCW_fnc_updatescore;

if (!isMultiplayer) then{
	saveGame;
};

playMusic "LeadTrack04a_F";

true;