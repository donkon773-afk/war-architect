/*
  Author: 
    Bidass

  Version:
    0.9.3

  Description:
    Client base script
*/

if (isNull player) exitWith{};
if (!hasInterface) exitWith{};

titleCut ["", "BLACK FADED", 9999];

// Client side 
TALK_QUEUE = [];
MESS_SHOWN = false;
MESS_HEIGHT = 0;
IN_INTRO_CUTSCENE = false;

//Briefing
player createDiaryRecord ["Diary",["Сохранить хорошую репутацию",
"Гражданские в секторе будут очень чувствительны к тому, как вы с ними разговариваете. Некоторые из них определенно враждебны нашему вмешательству. Вы можете взять их под стражу, это хороший момент для отслеживания потенциальных повстанцев в регионе. Вы должны избегать любых ошибок, потому что это может иметь тяжелые последствия для репутации наших войск в секторе. Чем больше вы причините им вреда, тем больше они могут присоединиться к повстанцам. Если вы столкнулись с некоторыми трудностями, можно убедить некоторых из них присоединиться к вашей команде (это будет стоить вам некоторых кредитов...). Помните об этих правилах и все будет в порядке."]];

//Briefing
player createDiaryRecord ["Diary",["Как накопить поддержку ? Побочные операции",
"Для выполнения этих задач вам понадобятся ресурсы из штаба. Они могли бы предоставить вам всю необходимую поддержку(Вертолеты, БПЛА, боеприпасы, эвакуация...). Но вы должны доказать им ценность ваших действий. Вы все знаете, что то, что мы здесь делаем, не очень популярно, даже в высшем командовании...<br/>Вот почему, в качестве побочных целей, вы должны вернуть мир в регионе. Есть несколько побочных миссий, которые вы можете выполнить :<br/><br/> Очистить дороги от СВУ<br/>Освободить заложников<br/>Уничтожить минометы<br/>Уничтожайте тайники с оружием<br/>Зачищайте блокпосты<br/>Ликвидация снайперских команд<br/><br/><br/>Вы можете попросить гражданских получить больше информации об этих операциях.</br>Ваша начальная точка уже защищена и расположена<marker name='marker_base'>на базе Southern Cross</marker>. Солдат удачи !"]];

player createDiaryRecord ["Diary",["Как найти командира ?",
"Для этого у вас есть два варианта : Найти и допросить вражеских офицеров, обнаруженных нашими беспилотниками. Они часто работают с механизированной пехотой, которую очень легко выследить с помощью наших спутников и дронов. Штаб свяжется с вами, если они нашли его.<br/><br/>Допросите гражданского начальника, находящегося в крупных городах, поговорите с мирными жителями, спросите у них информацию о местном начальнике. Если вы сохраните хорошую репутацию, они помогут нам.<br/>Вот фотография механизированной пехоты с офицером : <img image='images\officer.jpg' width='300' height='193'/>"]];

player createDiaryRecord ["Diary",["Побочная операция: командир повстанцев",
"Australia 2035: Southern Cross<br/><br/>Главная цель — обеспечить превосходство союзников: контроль 70% территории, истощение армии противника 70%, ликвидация трёх командиров и всех ключевых объектов. Западное побережье контролируют союзники. Поиск вражеского командира — дополнительная операция (+600 очков, +1 разведданные). Мы полагаем, что это значительно изменит ситуацию в этом регионе, который опустошен войной. На данный момент у нас нет информации о его точном местонахождении. Он, вероятно, скрывается в горах или лесах, кочуя с места на место очень часто вдали от конфликтных зон. Во-первых, вы должны получить информацию о его приблизительном нахождении.<br/><img image='images\target.jpg' width='302' height='190'/><br/><br/>"]];

 _nearLocations = nearestLocations [getPosWorld player, ["NameVillage","NameCity","NameCityCapital"],worldSize];
_loc = _nearLocations param [0,locationNull];


// If unit JIP
if (didJIP) then {
	 player setPos START_POSITION;
};

// If is admin
if (ENABLE_DIALOG && !didJIP) then {
	
	playMusic "AmbientTrack04_F";

	if ((leader GROUP_PLAYERS) != player) then{
		titleCut ["", "BLACK IN", 4];

		[] spawn {
			uisleep 4;
			[parseText "<t font='PuristaBold'  size='1.6'>Гражданская Война</t><br />by Bidass", true, nil, 12, 0.7, 0] spawn BIS_fnc_textTiles;
			uisleep 14;
			[
				[
					[format["Добро пожаловать на %1, ",worldName], "align = 'left' shadow = '1' size = '1.0'"],
					["","<br/>"], // line break
					["Ждите, администратор в данный момент настраивает", "align = 'left' shadow = '1' size = '1'"],
					["","<br/>"], // line break
					["параметры сценария...","align = 'left' shadow = '1' size = '1.0'"]
				]
			] spawn BIS_fnc_typeText2;
		};

		_randomPos = [getPos player, 200, 10000, 0, 0, 20, 0] call BIS_fnc_findSafePos;
		_randomPos set [2, 140];
		_targetPos = [_randomPos, 1000, 1100, 0, 0, 20, 0] call BIS_fnc_findSafePos;
		CONFIG_CAMERA = "camera" camcreate _randomPos;
		CONFIG_CAMERA cameraeffect ["internal", "back"];
		showCinemaBorder false;
		CONFIG_CAMERA camSetPos _randomPos;
		CONFIG_CAMERA camCommit 0;
		CONFIG_CAMERA camSetTarget _targetPos; 
		CONFIG_CAMERA camSetPos _targetPos;
		CONFIG_CAMERA camCommit 500;
	} else { 
		// He is the team leader => he administrates the mission
		[] call DCW_fnc_dialog;
	};

	// Just in case there is no config at all
	if (!isPlayer (leader GROUP_PLAYERS)) then {
		DCW_STARTED = true;
	};

	waitUntil {DCW_STARTED};

	// Close the dialog 
	if ((leader GROUP_PLAYERS) != player) then{
		CONFIG_CAMERA cameraeffect ["terminate", "back"];
		camDestroy CONFIG_CAMERA;
	} else {
	
	};

	DCW_STARTED = true;
	publicVariableServer "DCW_STARTED";

	hintSilent "";
} else {
	DCW_STARTED = true;
	publicVariableServer "DCW_STARTED";
};

if (DCW_HELI_INTRO && !DEBUG && !didJIP) then {
	IN_INTRO_CUTSCENE = true;
	[] call DCW_fnc_intro;
	IN_INTRO_CUTSCENE = false;
	if (leader GROUP_PLAYERS == player) then {
		publicVariableServer "IN_INTRO_CUTSCENE";
	};
};

uisleep .3;
titleCut ["", "BLACK FADED", 9999];
// Info text
[worldName, format["%1 км от %2", round(((getPos _loc) distance2D player)/10)/100,text _loc], str(date select 1) + "." + str(date select 2) + "." + str(date select 0), daytime call BIS_fnc_timeToString] spawn BIS_fnc_infoText;
uisleep 0.5;
"dynamicBlur" ppEffectEnable true;  
"dynamicBlur" ppEffectAdjust [6];   
"dynamicBlur" ppEffectCommit 0;     
"dynamicBlur" ppEffectAdjust [0.0];  
"dynamicBlur" ppEffectCommit 5;  
titleCut ["", "BLACK FADED", 1];
uisleep 1;
titleCut ["", "BLACK IN", 5];

// Enable radio
enableSentences true;
enableRadio true;

// init user respawn loop
[player] spawn DCW_fnc_respawn; //Respawn loop
sleep 1;
missionNamespace setVariable ["DCW_clientReady",true];

// Initial score display
[] call DCW_fnc_displayscore;

//Loop to check mines
iedBlasts=["Bo_Mk82","Rocket_03_HE_F","M_Mo_82mm_AT_LG","Bo_GBU12_LGB","Bo_GBU12_LGB_MI10","HelicopterExploSmall"];
iedJunks=["Land_Garbage_square3_F","Land_Garbage_square5_F","Land_Garbage_line_F"];

// Trigger the blasting effect
iedAct={	
	_iedObj=_this;
	if(mineActive _iedObj)then{

		_iedBlast = selectRandom iedBlasts;
		createVehicle[_iedBlast,(getPosATL _iedObj),[],0,"NONE"];
		createVehicle["Crater",(getPosATL _iedObj),[],0,"NONE"];

		{
			hideObject _x
		}forEach nearestObjects[getPosATL _iedObj,iedJunks,4];
		
		deleteVehicle _iedObj;
	};
};

[] spawn {
	while {true} do {
		{
			_mine = _x select 0;
			if (!(mineActive _mine) || !(alive _mine)) then {
				_junk = _x select 1;
				// Он в тайнике, это нормально. !
				if (player distance _junk < 250) then{

					// The mine is defused by the player
					_junk remoteExec ["DCW_fnc_success", 2, false];

					// Delete the mine
					IEDS = IEDS - [_x];
					publicVariable "IEDS";
				};
				
			} else {
				if (_mine distance player < 3  && (speed player > 4 || (stance player) != "PRONE")) then{
					_mine call iedAct;
				};
			};
			sleep .2;
		} foreach IEDS;
		sleep .4;
	};
};

// Hover effect on map;
addMissionEventHandler
[	"Map",
	{	
		params ["_isOpened","_isForced"];
		if (_isOpened) then {
			// Fetch markers from server silently
			[] spawn {
				params ["_markers"];
			 	_timer = time;
				_markers = [ missionNamespace, "MARKERS", []] call BIS_fnc_getServerVariable;
				CurrentMarker = "";
				["DCW-markerhover", "onEachFrame", {
					params ["_markers","_timer"];
					_map = findDisplay 12 displayCtrl 51; 
					_mapMarker = (ctrlMapMouseOver _map);
					// The hint is cleared only when the cursor leaves a settlement marker. Clearing it on every frame
					// wiped every other message shown while the map is open, order confirmations included.
					_map ctrlMapCursor ["Track","Track"];
					if (_mapMarker select 0 == "marker") then {
						_mkr = _mapMarker select 1; 

						// check the alpha level
						if (markerAlpha _mkr > 0) then {
							_map ctrlMapCursor ["Track","HC_overFriendly"];

							// Debug specific handling
							if (DEBUG) then {
								{
									if (_x getVariable["marker",""] == _mkr) then {
										hint format["Тип : %1",_x getVariable["DCW_type","unknown"]];
									};
								} foreach allUnits;
							};

							if ( ["dcw-cluster-",str _mkr] call BIS_fnc_inString && CurrentMarker != _mkr) then {
								CurrentMarker = _mkr;
								_marker = [_markers,_mkr] call DCW_fnc_getMarkerById;
								_compound = _marker select 0;
								_people = (_compound select 6);
								_population = (_people select 0) + (_people select 1) + (_people select 2) + (_people select 5) + (_people select 8); 
								_dbg =  "";
								if (DEBUG) then {
									_labels = ["Civilians","Snipers","Enemies","Cars","Ieds","Caches","Hostages","Mortars","Outposts","Friendlies"];
									{
										_dbg =  _dbg + format["<br/><t >%1:%2</t>",_labels select _foreachIndex,_x];
									}foreach _people;
									_dbg =  _dbg + format["<br/><t>Защита интересов государства:%1</t>",_compound select 16];
								};
								
								hintsilent parseText format["<t color='#cd8700' >%1</t><br/><t size='1.3'>Штат : %2</t><br/><t size='1.3'>Репутация : %3/100</t><br/><t size='1.3'>Население : %4</t>%5",(_marker select 0) select 14,((_marker select 0) select 12) call DCW_fnc_getCompoundStateLabel,(_marker select 0) select 13,_population,_dbg];
							} else {
								if !(["dcw-cluster-",str _mkr] call BIS_fnc_inString) then {
									if (CurrentMarker != "") then {hintSilent "";};
									CurrentMarker = "";
								};
							};
						}else {
							if (CurrentMarker != "") then {hintSilent "";};
							CurrentMarker = "";
						};
					} else{
						if (CurrentMarker != "") then {hintSilent "";};
						CurrentMarker = "";
					};

					// Refresh each 4 secs
					if (time == _timer + 4 ) then {
						_markers = [missionNamespace, "MARKERS", []] call BIS_fnc_getServerVariable;
						_timer = time;
					};

					if (!visibleMap) then {
						["DCW-markerhover", "onEachFrame"] call BIS_fnc_removeStackedEventHandler;
					};
				},[_markers,_timer]] call BIS_fnc_addStackedEventHandler;
			};
		};
	
	}
];

sleep 30;

if (!isMultiplayer) then{saveGame;};

