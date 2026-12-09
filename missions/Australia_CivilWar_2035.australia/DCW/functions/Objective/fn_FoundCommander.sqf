/*
  Author: 
    Bidass

  Version:
    0.9.3

  Description:
    Triggered when the approximate commander position is known

  Parameters:
    0: OBJECT - Unit with the task

  Returns:
    OBJECT - unit with the task 
*/


params["_unit"];
if (isNull ENEMY_COMMANDER || {!alive ENEMY_COMMANDER}) exitWith {false};

playMusic "BackgroundTrack02_F";

if (getMarkerColor "dcw_commander_dir" != "") then {
	deleteMarker "dcw_commander_dir";
};

_distance = _unit distance ENEMY_COMMANDER;
_distance = (round ((_distance + (( [-1,1] call BIS_fnc_selectRandom ) * random (50))) / 100)) * 100;
_dir = round([_unit,ENEMY_COMMANDER] call BIS_fnc_dirTo);
_marker = createMarker ["dcw_commander_dir",getPos _unit];
_marker setMarkerShape "ICON";
_marker setMarkerColor "ColorRed";
_marker setMarkerText "Последнее направление Командира !";
_marker setMarkerType "hd_arrow";
_marker setMarkerDir _dir;

[_unit,"Штаб, это группа «Браво», мы нашли предполагаемый лагерь, где командир отдыхал ночью. Мы будем держать вас на связи", true] remoteExec ["DCW_fnc_talk",GROUP_PLAYERS];

sleep 10;

[HQ,"Понял", true] remoteExec ["DCW_fnc_talk"];

sleep 10;

[_unit,format["Здесь есть какие-то следы ! Я думаю, что он двигался в этом направлении: %1 градус",str (_dir)], true] remoteExec ["DCW_fnc_talk",GROUP_PLAYERS];

sleep 10;

[_unit,format["Глядя на этот костер, я думаю, что он находится примерно в %1 метрах от нашей позиции... Я отметил его на карте.",str _distance], true] remoteExec ["DCW_fnc_talk",GROUP_PLAYERS];

sleep 10;

[HQ,"Хорошая работа солдат! Идите как можно быстрее на эту позицию. ", true] remoteExec ["DCW_fnc_talk",GROUP_PLAYERS];

if (getMarkerColor "dcw_commander_pos" != "") then {
	deleteMarker "dcw_commander_pos";
};


_pos = [getPos _unit,_distance,  _dir] call BIS_fnc_relPos;
_marker = createMarker ["dcw_commander_pos", _pos]; 
_marker setMarkerShape "ELLIPSE";
_marker setMarkerSize [200,200];
_marker setMarkerAlpha 1;
_marker setMarkerColor "ColorRed";
_marker setMarkerText "Предполагаемая позиция командира!";

{
	["maintask", _x, [ "Идите на продполагаемую позицию  командира. Вы можете использовать беспилотники, чтобы легко найти его. Он, вероятно, попытается сбежать, если вы атакуете его людей. Если вы не сможете его найти, допросите лейтенанта или главу поселка.","Найдите командира","Найти командира"], _pos, "ASSIGNED", 1, true, true,""] remoteExec ["BIS_fnc_setTask" ,_x , true];
} foreach ([] call DCW_fnc_allPlayers);

if (!isMultiplayer) then {
	saveGame;
};