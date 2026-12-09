class DCW_Static_Config {
class Header
{
	gameType =  Coop;	// Game type
	minPlayers =  1;	// minimum number of players the mission supports
	maxPlayers = 10;	// maximum number of players the mission supports
};  

disabledAI= 1;
enableDebugConsole[] = {"76561197974435552"}; 
allowFunctionsLog = 1;
author = "Bidass"; 
briefing = 0;
briefingName = "Dynamic Civil War Malden 0.9.3"; 
onLoadMission = "$STR_DCW_description_onLoadMission";
loadScreen = "images\loadscreen01.jpg";  
overviewPicture = "images\loadscreen02.jpg";  
overviewText = "Ваша основная задача-найти и убить вражеского командира. Вы должны будете предотвратить распространение мятежа по всей стране. Сектор полон повстанцев, и вам придется пройти через все виды опасности: СВУ, минометы, конвой, вражеский патруль, переодетый гражданский... Держите гражданских на своей стороне, потому что они могут стать врагами.";
overviewTextLocked = "Ваша основная задача-найти и убить вражеского командира. Вы должны будете предотвратить распространение мятежа по всей стране.Сектор полон повстанцев, и вам придется пройти через все виды опасности: СВУ, минометы, конвой, вражеский патруль, переодетый гражданский... Держите гражданских на своей стороне, потому что они могут стать врагами.";
wreckManagerMode = 2; 
wreckRemovalMinTime = 12;   
wreckRemovalMaxTime = 13;  
wreckLimit = 15;  
respawnOnStart = -1;  
corpseManagerMode = 1; 
corpseLimit = 25; 
ReviveMode = 0;                         //0: disabled, 1: enabled, 2: controlled by player attributes
ReviveUnconsciousStateMode = 0;         //0: basic, 1: advanced, 2: realistic
ReviveRequiredTrait = 0;                //0: none, 1: medic trait is required
ReviveRequiredItems = 2;                //0: none, 1: medkit, 2: medkit or first aid kit
ReviveRequiredItemsFakConsumed = 1;     //0: first aid kit is not consumed upon revive, 1: first aid kit is consumed
ReviveDelay = 10;                        //time needed to revive someone (in secs)
ReviveMedicSpeedMultiplier = 2;         //speed multiplier for revive performed by medic
ReviveForceRespawnDelay = 3;            //time needed to perform force respawn (in secs)
ReviveBleedOutDelay = 120;              //unconscious state duration (in secs)
keys[] = {"key1"};
keysLimit = 1; 
taskManagement_propagate = 1;
  
//--------------------------------------------------------------
//---------------------    MUSICS    ---------------------------
//--------------------------------------------------------------

class CfgMusic
{
  	tracks[]=
  	{
      		seal,axe
  	};
    class seal
    {
          name = "seal";
          sound[] = {"\music\seal.ogg", 1, 1.0};
    };
     class axe
    {
          name = "axe";
          sound[] = {"\music\axe.ogg", 1, 1.0};
    };
};



class Params
{
	
	class AISkill
	{
		title = "$STR_DCW_missionParameters_AiSkill"; // Param name visible in the list
		values[] = {0,1,2}; // Values; must be integers; has to have the same number of elements as 'texts'
		texts[] = {"$STR_DCW_missionParameters_recruit","$STR_DCW_missionParameters_regular","$STR_DCW_missionParameters_veteran"}; // Description of each selectable item
		default = 2; // Default value; must be listed in 'values' array, otherwise 0 is used
	};
	class Debug
	{
		title = "$STR_DCW_missionParameters_debug";
		texts[] = {"$STR_DCW_missionParameters_yes","$STR_DCW_missionParameters_no"};
		values[] = {1,0};
		default = 0;
		isGlobal = 1; 
	};
	class Respawn
	{
		title = "$STR_DCW_missionParameters_respawn";
		texts[] = {"$STR_DCW_missionParameters_yesdefault","$STR_DCW_missionParameters_no"};
		values[] = {1,0};
		default = 1;
		isGlobal = 1; 
	};
	class Reviving
	{
		title = "$STR_DCW_missionParameters_reviving";
		texts[] = {"$STR_DCW_missionParameters_yesdefault","$STR_DCW_missionParameters_no"};
		values[] = {1,0};
		default = 1;
		isGlobal = 1; 
	};
	class NumberRespawn
	{
		title = "$STR_DCW_missionParameters_numberRespawn";
		texts[] = {"$STR_DCW_configDialogFunctions_respawnNone","1","2","3","$STR_DCW_missionParameters_4default","5","10","50","$STR_DCW_missionParameters_unlimited"};
		values[] = {0,1,2,4,5,10,50,9999};
		default = 4;
		isGlobal = 0; 
	};
	class Daytime
	{
		title = "$STR_DCW_missionParameters_time";
		texts[] = {"$STR_DCW_missionParameters_earlyMorning","$STR_DCW_missionParameters_sunRise","$STR_DCW_missionParameters_morning","$STR_DCW_missionParameters_morningAdvanced","$STR_DCW_missionParameters_noon","$STR_DCW_missionParameters_startAfternoon","$STR_DCW_missionParameters_afternoon","$STR_DCW_missionParameters_endAfternoon","$STR_DCW_missionParameters_sunset","$STR_DCW_missionParameters_evening","$STR_DCW_missionParameters_midnight","$STR_DCW_missionParameters_darknight"};
		values[] = {4,6,8,10,12,14,16,18,20,22,0,2};
		default = 12;
		function = "BIS_fnc_paramDaytime"; // (Optional) [[Functions_Library_(Arma_3)|Function]] [[call]]ed when player joins, selected value is passed as an argument
		isGlobal = 1; // (Optional) 1 to execute script / function locally for every player who joins, 0 to do it only on server
	};
	//#include "\a3\Functions_F\Params\paramRevive.hpp"
};

///////////////////////////////////////////////////////////////////////////
/// Styles
///////////////////////////////////////////////////////////////////////////

// Control types
#define CT_STATIC           0
#define CT_BUTTON           1
#define CT_EDIT             2
#define CT_SLIDER           3
#define CT_COMBO            4
#define CT_LISTBOX          5
#define CT_TOOLBOX          6
#define CT_CHECKBOXES       7
#define CT_PROGRESS         8
#define CT_HTML             9
#define CT_STATIC_SKEW      10
#define CT_ACTIVETEXT       11
#define CT_TREE             12
#define CT_STRUCTURED_TEXT  13
#define CT_CONTEXT_MENU     14
#define CT_CONTROLS_GROUP   15
#define CT_SHORTCUTBUTTON   16
#define CT_XKEYDESC         40
#define CT_XBUTTON          41
#define CT_XLISTBOX         42
#define CT_XSLIDER          43
#define CT_XCOMBO           44
#define CT_ANIMATED_TEXTURE 45
#define CT_OBJECT           80
#define CT_OBJECT_ZOOM      81
#define CT_OBJECT_CONTAINER 82
#define CT_OBJECT_CONT_ANIM 83
#define CT_LINEBREAK        98
#define CT_USER             99
#define CT_MAP              100
#define CT_MAP_MAIN         101
#define CT_LISTNBOX         102
#define CT_CHECKBOX         77

// Static styles
#define ST_POS            0x0F
#define ST_HPOS           0x03
#define ST_VPOS           0x0C
#define ST_LEFT           0x00
#define ST_RIGHT          0x01
#define ST_CENTER         0x02
#define ST_DOWN           0x04
#define ST_UP             0x08
#define ST_VCENTER        0x0C

#define ST_TYPE           0xF0
#define ST_SINGLE         0x00
#define ST_MULTI          0x10
#define ST_TITLE_BAR      0x20
#define ST_PICTURE        0x30
#define ST_FRAME          0x40
#define ST_BACKGROUND     0x50
#define ST_GROUP_BOX      0x60
#define ST_GROUP_BOX2     0x70
#define ST_HUD_BACKGROUND 0x80
#define ST_TILE_PICTURE   0x90
#define ST_WITH_RECT      0xA0
#define ST_LINE           0xB0

#define ST_SHADOW         0x100
#define ST_NO_RECT        0x200
#define ST_KEEP_ASPECT_RATIO  0x800

#define ST_TITLE          ST_TITLE_BAR + ST_CENTER

// Slider styles
#define SL_DIR            0x400
#define SL_VERT           0
#define SL_HORZ           0x400

#define SL_TEXTURES       0x10

// progress bar 
#define ST_VERTICAL       0x01
#define ST_HORIZONTAL     0

// Listbox styles
#define LB_TEXTURES       0x10
#define LB_MULTI          0x20

// Tree styles
#define TR_SHOWROOT       1
#define TR_AUTOCOLLAPSE   2

// MessageBox styles
#define MB_BUTTON_OK      1
#define MB_BUTTON_CANCEL  2
#define MB_BUTTON_USER    4


class RscMapControl
{
	deletable = 0;
	widthRailWay = 1; //add new option on update
	fade = 0;
	access = 0;
	type = CT_MAP_MAIN;
	idc = 51;
	style = ST_MULTI + ST_TITLE_BAR;
	colorBackground[] = {0.969,0.957,0.949,1};
	colorOutside[] = {0,0,0,1};
	colorText[] = {0,0,0,1};
	font = "TahomaB";
	sizeEx = 0.04;
	colorSea[] = {0.467,0.631,0.851,0.5};
	colorForest[] = {0.624,0.78,0.388,0.5};
	colorRocks[] = {0,0,0,0.3};
	colorCountlines[] = {0.572,0.354,0.188,0.25};
	colorMainCountlines[] = {0.572,0.354,0.188,0.5};
	colorCountlinesWater[] = {0.491,0.577,0.702,0.3};
	colorMainCountlinesWater[] = {0.491,0.577,0.702,0.6};
	colorForestBorder[] = {0,0,0,0};
	colorRocksBorder[] = {0,0,0,0};
	colorPowerLines[] = {0.1,0.1,0.1,1};
	colorRailWay[] = {0.8,0.2,0,1};
	colorNames[] = {0.1,0.1,0.1,0.9};
	colorInactive[] = {1,1,1,0.5};
	colorLevels[] = {0.286,0.177,0.094,0.5};
	colorTracks[] = {0.84,0.76,0.65,0.15};
	colorRoads[] = {0.7,0.7,0.7,1};
	colorMainRoads[] = {0.9,0.5,0.3,1};
	colorTracksFill[] = {0.84,0.76,0.65,1};
	colorRoadsFill[] = {1,1,1,1};
	colorMainRoadsFill[] = {1,0.6,0.4,1};
	colorGrid[] = {0.1,0.1,0.1,0.6};
	colorGridMap[] = {0.1,0.1,0.1,0.6};
	stickX[] = {0.2,["Gamma",1,1.5]};
	stickY[] = {0.2,["Gamma",1,1.5]};
	class Legend
	{
		colorBackground[] = {1,1,1,0.5};
		color[] = {0,0,0,1};
		x = SafeZoneX + GUI_GRID_W;
		y = SafeZoneY + safezoneH - 4.5 * GUI_GRID_H;
		w = 10 * GUI_GRID_W;
		h = 3.5 * GUI_GRID_H;
		font = "RobotoCondensed";
		sizeEx = GUI_TEXT_SIZE_SMALL;
	};
	class ActiveMarker
	{
		color[] = {0.3,0.1,0.9,1};
		size = 50;
	};
	class Command
	{
		color[] = {1,1,1,1};
		icon = "\a3\ui_f\data\map\mapcontrol\waypoint_ca.paa";
		size = 18;
		importance = 1;
		coefMin = 1;
		coefMax = 1;
	};
	class Task
	{
		taskNone = "#(argb,8,8,3)color(0,0,0,0)";
		taskCreated = "#(argb,8,8,3)color(0,0,0,1)";
		taskAssigned = "#(argb,8,8,3)color(1,1,1,1)";
		taskSucceeded = "#(argb,8,8,3)color(0,1,0,1)";
		taskFailed = "#(argb,8,8,3)color(1,0,0,1)";
		taskCanceled = "#(argb,8,8,3)color(1,0.5,0,1)";
		colorCreated[] = {1,1,1,1};
		colorCanceled[] = {0.7,0.7,0.7,1};
		colorDone[] = {0.7,1,0.3,1};
		colorFailed[] = {1,0.3,0.2,1};
		color[] =
		{
			"(profilenamespace getvariable ['IGUI_TEXT_RGB_R',0])",
			"(profilenamespace getvariable ['IGUI_TEXT_RGB_G',1])",
			"(profilenamespace getvariable ['IGUI_TEXT_RGB_B',1])",
			"(profilenamespace getvariable ['IGUI_TEXT_RGB_A',0.8])"
		};
		icon = "\A3\ui_f\data\map\mapcontrol\taskIcon_CA.paa";
		iconCreated = "\A3\ui_f\data\map\mapcontrol\taskIconCreated_CA.paa";
		iconCanceled = "\A3\ui_f\data\map\mapcontrol\taskIconCanceled_CA.paa";
		iconDone = "\A3\ui_f\data\map\mapcontrol\taskIconDone_CA.paa";
		iconFailed = "\A3\ui_f\data\map\mapcontrol\taskIconFailed_CA.paa";
		size = 27;
		importance = 1;
		coefMin = 1;
		coefMax = 1;
	};
	class CustomMark
	{
		color[] = {1,1,1,1};
		icon = "\a3\ui_f\data\map\mapcontrol\custommark_ca.paa";
		size = 18;
		importance = 1;
		coefMin = 1;
		coefMax = 1;
	};
	class Tree
	{
		color[] = {0.45,0.64,0.33,0.4};
		icon = "\A3\ui_f\data\map\mapcontrol\bush_ca.paa";
		size = 12;
		importance = "0.9 * 16 * 0.05";
		coefMin = 0.25;
		coefMax = 4;
	};
	class SmallTree
	{
		color[] = {0.45,0.64,0.33,0.4};
		icon = "\A3\ui_f\data\map\mapcontrol\bush_ca.paa";
		size = 12;
		importance = "0.6 * 12 * 0.05";
		coefMin = 0.25;
		coefMax = 4;
	};
	class Bush
	{
		color[] = {0.45,0.64,0.33,0.4};
		icon = "\A3\ui_f\data\map\mapcontrol\bush_ca.paa";
		size = "14/2";
		importance = "0.2 * 14 * 0.05 * 0.05";
		coefMin = 0.25;
		coefMax = 4;
	};
	class Church
	{
		color[] = {1,1,1,1};
		icon = "\A3\ui_f\data\map\mapcontrol\church_CA.paa";
		size = 24;
		importance = 1;
		coefMin = 0.85;
		coefMax = 1;
	};
	class Chapel
	{
		color[] = {0,0,0,1};
		icon = "\A3\ui_f\data\map\mapcontrol\Chapel_CA.paa";
		size = 24;
		importance = 1;
		coefMin = 0.85;
		coefMax = 1;
	};
	class Cross
	{
		color[] = {0,0,0,1};
		icon = "\A3\ui_f\data\map\mapcontrol\Cross_CA.paa";
		size = 24;
		importance = 1;
		coefMin = 0.85;
		coefMax = 1;
	};
	class Rock
	{
		color[] = {0.1,0.1,0.1,0.8};
		icon = "\A3\ui_f\data\map\mapcontrol\rock_ca.paa";
		size = 12;
		importance = "0.5 * 12 * 0.05";
		coefMin = 0.25;
		coefMax = 4;
	};
	class Bunker
	{
		color[] = {0,0,0,1};
		icon = "\A3\ui_f\data\map\mapcontrol\bunker_ca.paa";
		size = 14;
		importance = "1.5 * 14 * 0.05";
		coefMin = 0.25;
		coefMax = 4;
	};
	class Fortress
	{
		color[] = {0,0,0,1};
		icon = "\A3\ui_f\data\map\mapcontrol\bunker_ca.paa";
		size = 16;
		importance = "2 * 16 * 0.05";
		coefMin = 0.25;
		coefMax = 4;
	};
	class Fountain
	{
		color[] = {0,0,0,1};
		icon = "\A3\ui_f\data\map\mapcontrol\fountain_ca.paa";
		size = 11;
		importance = "1 * 12 * 0.05";
		coefMin = 0.25;
		coefMax = 4;
	};
	class ViewTower
	{
		color[] = {0,0,0,1};
		icon = "\A3\ui_f\data\map\mapcontrol\viewtower_ca.paa";
		size = 16;
		importance = "2.5 * 16 * 0.05";
		coefMin = 0.5;
		coefMax = 4;
	};
	class Lighthouse
	{
		color[] = {1,1,1,1};
		icon = "\A3\ui_f\data\map\mapcontrol\lighthouse_CA.paa";
		size = 24;
		importance = 1;
		coefMin = 0.85;
		coefMax = 1;
	};
	class Quay
	{
		color[] = {1,1,1,1};
		icon = "\A3\ui_f\data\map\mapcontrol\quay_CA.paa";
		size = 24;
		importance = 1;
		coefMin = 0.85;
		coefMax = 1;
	};
	class Fuelstation
	{
		color[] = {1,1,1,1};
		icon = "\A3\ui_f\data\map\mapcontrol\fuelstation_CA.paa";
		size = 24;
		importance = 1;
		coefMin = 0.85;
		coefMax = 1;
	};
	class Hospital
	{
		color[] = {1,1,1,1};
		icon = "\A3\ui_f\data\map\mapcontrol\hospital_CA.paa";
		size = 24;
		importance = 1;
		coefMin = 0.85;
		coefMax = 1;
	};
	class BusStop
	{
		color[] = {1,1,1,1};
		icon = "\A3\ui_f\data\map\mapcontrol\busstop_CA.paa";
		size = 24;
		importance = 1;
		coefMin = 0.85;
		coefMax = 1;
	};
	class LineMarker
	{
		textureComboBoxColor = "#(argb,8,8,3)color(1,1,1,1)";
		lineWidthThin = 0.008;
		lineWidthThick = 0.014;
		lineDistanceMin = 3e-005;
		lineLengthMin = 5;
	};
	class Transmitter
	{
		color[] = {1,1,1,1};
		icon = "\A3\ui_f\data\map\mapcontrol\transmitter_CA.paa";
		size = 24;
		importance = 1;
		coefMin = 0.85;
		coefMax = 1;
	};
	class Stack
	{
		color[] = {0,0,0,1};
		icon = "\A3\ui_f\data\map\mapcontrol\stack_ca.paa";
		size = 16;
		importance = "2 * 16 * 0.05";
		coefMin = 0.4;
		coefMax = 2;
	};
	class Ruin
	{
		color[] = {0,0,0,1};
		icon = "\A3\ui_f\data\map\mapcontrol\ruin_ca.paa";
		size = 16;
		importance = "1.2 * 16 * 0.05";
		coefMin = 1;
		coefMax = 4;
	};
	class Tourism
	{
		color[] = {0,0,0,1};
		icon = "\A3\ui_f\data\map\mapcontrol\tourism_ca.paa";
		size = 16;
		importance = "1 * 16 * 0.05";
		coefMin = 0.7;
		coefMax = 4;
	};
	class Watertower
	{
		color[] = {1,1,1,1};
		icon = "\A3\ui_f\data\map\mapcontrol\watertower_CA.paa";
		size = 24;
		importance = 1;
		coefMin = 0.85;
		coefMax = 1;
	};
	class Waypoint
	{
		color[] = {1,1,1,1};
		importance = 1;
		coefMin = 1;
		coefMax = 1;
		icon = "\a3\ui_f\data\map\mapcontrol\waypoint_ca.paa";
		size = 18;
	};
	class WaypointCompleted
	{
		color[] = {1,1,1,1};
		importance = 1;
		coefMin = 1;
		coefMax = 1;
		icon = "\a3\ui_f\data\map\mapcontrol\waypointcompleted_ca.paa";
		size = 18;
	};
	moveOnEdges = 1;
	x = "SafeZoneXAbs";
	y = SafeZoneY + 1.5 * GUI_GRID_H;
	w = "SafeZoneWAbs";
	h = SafeZoneH - 1.5 * GUI_GRID_H;
	shadow = 0;
	ptsPerSquareSea = 5;
	ptsPerSquareTxt = 20;
	ptsPerSquareCLn = 10;
	ptsPerSquareExp = 10;
	ptsPerSquareCost = 10;
	ptsPerSquareFor = 9;
	ptsPerSquareForEdge = 9;
	ptsPerSquareRoad = 6;
	ptsPerSquareObj = 9;
	showCountourInterval = 0;
	scaleMin = 0.001;
	scaleMax = 1;
	scaleDefault = 0.16;
	maxSatelliteAlpha = 0.85;
	alphaFadeStartScale = 2;
	alphaFadeEndScale = 2;
	colorTrails[] = {0.84,0.76,0.65,0.15};
	colorTrailsFill[] = {0.84,0.76,0.65,0.65};
	fontLabel = "RobotoCondensed";
	sizeExLabel = GUI_TEXT_SIZE_SMALL;
	fontGrid = "TahomaB";
	sizeExGrid = 0.02;
	fontUnits = "TahomaB";
	sizeExUnits = GUI_TEXT_SIZE_SMALL;
	fontNames = "EtelkaNarrowMediumPro";
	sizeExNames = GUI_TEXT_SIZE_SMALL * 2;
	fontInfo = "RobotoCondensed";
	sizeExInfo = GUI_TEXT_SIZE_SMALL;
	fontLevel = "TahomaB";
	sizeExLevel = 0.02;
	text = "#(argb,8,8,3)color(1,1,1,1)";
	idcMarkerColor = -1;
	idcMarkerIcon = -1;
	textureComboBoxColor = "#(argb,8,8,3)color(1,1,1,1)";
	showMarkers = 1;
	class power
	{
		icon = "\A3\ui_f\data\map\mapcontrol\power_CA.paa";
		size = 24;
		importance = 1;
		coefMin = 0.85;
		coefMax = 1;
		color[] = {1,1,1,1};
	};
	class powersolar
	{
		icon = "\A3\ui_f\data\map\mapcontrol\powersolar_CA.paa";
		size = 24;
		importance = 1;
		coefMin = 0.85;
		coefMax = 1;
		color[] = {1,1,1,1};
	};
	class powerwave
	{
		icon = "\A3\ui_f\data\map\mapcontrol\powerwave_CA.paa";
		size = 24;
		importance = 1;
		coefMin = 0.85;
		coefMax = 1;
		color[] = {1,1,1,1};
	};
	class powerwind
	{
		icon = "\A3\ui_f\data\map\mapcontrol\powerwind_CA.paa";
		size = 24;
		importance = 1;
		coefMin = 0.85;
		coefMax = 1;
		color[] = {1,1,1,1};
	};
	class Shipwreck
	{
		icon = "\A3\ui_f\data\map\mapcontrol\Shipwreck_CA.paa";
		size = 24;
		importance = 1;
		coefMin = 0.85;
		coefMax = 1;
		color[] = {0,0,0,1};
	};
};

///////////////////////////////////////////////////////////////////////////
/// Base Classes
///////////////////////////////////////////////////////////////////////////
class RscText
{
	deletable = 0;
	fade = 0;
	access = 0;
	type = 0;
	idc = -1;
	colorBackground[] = 
	{
		0,
		0,
		0,
		0
	};
	colorText[] = 
	{
		1,
		1,
		1,
		1
	};
	text = "";
	fixedWidth = 0;
	x = 0;
	y = 0;
	h = 0.037;
	w = 0.3;
	style = 0;
	shadow = 1;
	colorShadow[] = 
	{
		0,
		0,
		0,
		0.5
	};
	font = "RobotoCondensed";
	SizeEx = "(((((safezoneW / safezoneH) min 1.2) / 1.2) / 25) * 1)";
	linespacing = 1;
	tooltipColorText[] = 
	{
		1,
		1,
		1,
		1
	};
	tooltipColorBox[] = 
	{
		1,
		1,
		1,
		1
	};
	tooltipColorShade[] = 
	{
		0,
		0,
		0,
		0.65
	};
};
class RscStructuredText
{
	deletable = 0;
	fade = 0;
	access = 0;
	type = 13;
	idc = -1;
	style = 0;
	colorText[] = 
	{
		1,
		1,
		1,
		1
	};
	class Attributes
	{
		font = "RobotoCondensed";
		color = "#ffffff";
		colorLink = "#D09B43";
		align = "left";
		shadow = 1;
	};
	x = 0;
	y = 0;
	h = 0.035;
	w = 0.1;
	text = "";
	size = "(((((safezoneW / safezoneH) min 1.2) / 1.2) / 25) * 1)";
	shadow = 1;
};
class RscPicture
{
	deletable = 0;
	fade = 0;
	access = 0;
	type = 0;
	idc = -1;
	style = 48;
	colorBackground[] = 
	{
		0,
		0,
		0,
		0
	};
	colorText[] = 
	{
		1,
		1,
		1,
		1
	};
	font = "TahomaB";
	sizeEx = 0;
	lineSpacing = 0;
	text = "";
	fixedWidth = 0;
	shadow = 0;
	x = 0;
	y = 0;
	w = 0.2;
	h = 0.15;
	tooltipColorText[] = 
	{
		1,
		1,
		1,
		1
	};
	tooltipColorBox[] = 
	{
		1,
		1,
		1,
		1
	};
	tooltipColorShade[] = 
	{
		0,
		0,
		0,
		0.65
	};
};
class RscEdit
{
	deletable = 0;
	fade = 0;
	access = 0;
	type = 2;
	x = 0;
	y = 0;
	h = 0.04;
	w = 0.2;
	colorBackground[] = 
	{
		0,
		0,
		0,
		0
	};
	colorText[] = 
	{
		0.95,
		0.95,
		0.95,
		1
	};
	colorDisabled[] = 
	{
		1,
		1,
		1,
		0.25
	};
	colorSelection[] = 
	{
		"(profilenamespace getvariable ['GUI_BCG_RGB_R',0.77])",
		"(profilenamespace getvariable ['GUI_BCG_RGB_G',0.51])",
		"(profilenamespace getvariable ['GUI_BCG_RGB_B',0.08])",
		1
	};
	autocomplete = "";
	text = "";
	size = 0.2;
	style = "0x00 + 0x40";
	font = "RobotoCondensed";
	shadow = 2;
	sizeEx = "(((((safezoneW / safezoneH) min 1.2) / 1.2) / 25) * 1)";
	canModify = 1;
	tooltipColorText[] = 
	{
		1,
		1,
		1,
		1
	};
	tooltipColorBox[] = 
	{
		1,
		1,
		1,
		1
	};
	tooltipColorShade[] = 
	{
		0,
		0,
		0,
		0.65
	};
};
class RscCombo
{
	deletable = 0;
	fade = 0;
	access = 0;
	type = 4;
	colorSelect[] = 
	{
		0,
		0,
		0,
		1
	};
	colorText[] = 
	{
		1,
		1,
		1,
		1
	};
	colorBackground[] = 
	{
		0,
		0,
		0,
		1
	};
	colorScrollbar[] = 
	{
		1,
		0,
		0,
		1
	};
	colorDisabled[] = 
	{
		1,
		1,
		1,
		0.25
	};
	colorPicture[] = 
	{
		1,
		1,
		1,
		1
	};
	colorPictureSelected[] = 
	{
		1,
		1,
		1,
		1
	};
	colorPictureDisabled[] = 
	{
		1,
		1,
		1,
		0.25
	};
	colorPictureRight[] = 
	{
		1,
		1,
		1,
		1
	};
	colorPictureRightSelected[] = 
	{
		1,
		1,
		1,
		1
	};
	colorPictureRightDisabled[] = 
	{
		1,
		1,
		1,
		0.25
	};
	colorTextRight[] = 
	{
		1,
		1,
		1,
		1
	};
	colorSelectRight[] = 
	{
		0,
		0,
		0,
		1
	};
	colorSelect2Right[] = 
	{
		0,
		0,
		0,
		1
	};
	tooltipColorText[] = 
	{
		1,
		1,
		1,
		1
	};
	tooltipColorBox[] = 
	{
		1,
		1,
		1,
		1
	};
	tooltipColorShade[] = 
	{
		0,
		0,
		0,
		0.65
	};
	soundSelect[] = 
	{
		"\A3\ui_f\data\sound\RscCombo\soundSelect",
		0.1,
		1
	};
	soundExpand[] = 
	{
		"\A3\ui_f\data\sound\RscCombo\soundExpand",
		0.1,
		1
	};
	soundCollapse[] = 
	{
		"\A3\ui_f\data\sound\RscCombo\soundCollapse",
		0.1,
		1
	};
	maxHistoryDelay = 1;
	class ComboScrollBar
	{
		color[] = 
		{
			1,
			1,
			1,
			1
		};
	};
	style = "0x10 + 0x200";
	font = "RobotoCondensed";
	sizeEx = "(((((safezoneW / safezoneH) min 1.2) / 1.2) / 25) * 1)";
	shadow = 0;
	x = 0;
	y = 0;
	w = 0.12;
	h = 0.035;
	colorSelectBackground[] = 
	{
		1,
		1,
		1,
		0.7
	};
	arrowEmpty = "\A3\ui_f\data\GUI\RscCommon\rsccombo\arrow_combo_ca.paa";
	arrowFull = "\A3\ui_f\data\GUI\RscCommon\rsccombo\arrow_combo_active_ca.paa";
	wholeHeight = 0.45;
	colorActive[] = 
	{
		1,
		0,
		0,
		1
	};
};
class RscListBox
{
	deletable = 0;
	fade = 0;
	access = 0;
	type = 5;
	rowHeight = 0;
	colorText[] = 
	{
		1,
		1,
		1,
		1
	};
	colorDisabled[] = 
	{
		1,
		1,
		1,
		0.25
	};
	colorScrollbar[] = 
	{
		1,
		0,
		0,
		0
	};
	colorSelect[] = 
	{
		0,
		0,
		0,
		1
	};
	colorSelect2[] = 
	{
		0,
		0,
		0,
		1
	};
	colorSelectBackground[] = 
	{
		0.95,
		0.95,
		0.95,
		1
	};
	colorSelectBackground2[] = 
	{
		1,
		1,
		1,
		0.5
	};
	colorBackground[] = 
	{
		0,
		0,
		0,
		0.3
	};
	soundSelect[] = 
	{
		"\A3\ui_f\data\sound\RscListbox\soundSelect",
		0.09,
		1
	};
	autoScrollSpeed = -1;
	autoScrollDelay = 5;
	autoScrollRewind = 0;
	arrowEmpty = "#(argb,8,8,3)color(1,1,1,1)";
	arrowFull = "#(argb,8,8,3)color(1,1,1,1)";
	colorPicture[] = 
	{
		1,
		1,
		1,
		1
	};
	colorPictureSelected[] = 
	{
		1,
		1,
		1,
		1
	};
	colorPictureDisabled[] = 
	{
		1,
		1,
		1,
		0.25
	};
	colorPictureRight[] = 
	{
		1,
		1,
		1,
		1
	};
	colorPictureRightSelected[] = 
	{
		1,
		1,
		1,
		1
	};
	colorPictureRightDisabled[] = 
	{
		1,
		1,
		1,
		0.25
	};
	colorTextRight[] = 
	{
		1,
		1,
		1,
		1
	};
	colorSelectRight[] = 
	{
		0,
		0,
		0,
		1
	};
	colorSelect2Right[] = 
	{
		0,
		0,
		0,
		1
	};
	tooltipColorText[] = 
	{
		1,
		1,
		1,
		1
	};
	tooltipColorBox[] = 
	{
		1,
		1,
		1,
		1
	};
	tooltipColorShade[] = 
	{
		0,
		0,
		0,
		0.65
	};
	class ListScrollBar
	{
		color[] = 
		{
			1,
			1,
			1,
			1
		};
		autoScrollEnabled = 1;
	};
	x = 0;
	y = 0;
	w = 0.3;
	h = 0.3;
	style = 16;
	font = "RobotoCondensed";
	sizeEx = "(((((safezoneW / safezoneH) min 1.2) / 1.2) / 25) * 1)";
	shadow = 0;
	colorShadow[] = 
	{
		0,
		0,
		0,
		0.5
	};
	period = 1.2;
	maxHistoryDelay = 1;
};
class RscButton
{
	deletable = 0;
	fade = 0;
	access = 0;
	type = 1;
	text = "";
	colorText[] = 
	{
		1,
		1,
		1,
		1
	};
	colorDisabled[] = 
	{
		1,
		1,
		1,
		0.25
	};
	colorBackground[] = 
	{
		0,
		0,
		0,
		0.5
	};
	colorBackgroundDisabled[] = 
	{
		0,
		0,
		0,
		0.5
	};
	colorBackgroundActive[] = 
	{
		0,
		0,
		0,
		1
	};
	colorFocused[] = 
	{
		0,
		0,
		0,
		1
	};
	colorShadow[] = 
	{
		0,
		0,
		0,
		0
	};
	colorBorder[] = 
	{
		0,
		0,
		0,
		1
	};
	soundEnter[] = 
	{
		"\A3\ui_f\data\sound\RscButton\soundEnter",
		0.09,
		1
	};
	soundPush[] = 
	{
		"\A3\ui_f\data\sound\RscButton\soundPush",
		0.09,
		1
	};
	soundClick[] = 
	{
		"\A3\ui_f\data\sound\RscButton\soundClick",
		0.09,
		1
	};
	soundEscape[] = 
	{
		"\A3\ui_f\data\sound\RscButton\soundEscape",
		0.09,
		1
	};
	idc = -1;
	style = 2;
	x = 0;
	y = 0;
	w = 0.095589;
	h = 0.039216;
	shadow = 2;
	font = "RobotoCondensed";
	sizeEx = "(((((safezoneW / safezoneH) min 1.2) / 1.2) / 25) * 1)";
	offsetX = 0;
	offsetY = 0;
	offsetPressedX = 0;
	offsetPressedY = 0;
	borderSize = 0;
};
class RscShortcutButton
{
	deletable = 0;
	fade = 0;
	type = 16;
	x = 0.1;
	y = 0.1;
	class HitZone
	{
		left = 0;
		top = 0;
		right = 0;
		bottom = 0;
	};
	class ShortcutPos
	{
		left = 0;
		top = "(((((safezoneW / safezoneH) min 1.2) / 1.2) / 20) - (((((safezoneW / safezoneH) min 1.2) / 1.2) / 25) * 1)) / 2";
		w = "(((((safezoneW / safezoneH) min 1.2) / 1.2) / 25) * 1) * (3/4)";
		h = "(((((safezoneW / safezoneH) min 1.2) / 1.2) / 25) * 1)";
	};
	class TextPos
	{
		left = "(((((safezoneW / safezoneH) min 1.2) / 1.2) / 25) * 1) * (3/4)";
		top = "(((((safezoneW / safezoneH) min 1.2) / 1.2) / 20) - (((((safezoneW / safezoneH) min 1.2) / 1.2) / 25) * 1)) / 2";
		right = 0.005;
		bottom = 0;
	};
	shortcuts[] = 
	{
	};
	textureNoShortcut = "#(argb,8,8,3)color(0,0,0,0)";
	color[] = 
	{
		1,
		1,
		1,
		1
	};
	colorFocused[] = 
	{
		1,
		1,
		1,
		1
	};
	color2[] = 
	{
		0.95,
		0.95,
		0.95,
		1
	};
	colorDisabled[] = 
	{
		1,
		1,
		1,
		0.25
	};
	colorBackground[] = 
	{
		"(profilenamespace getvariable ['GUI_BCG_RGB_R',0.77])",
		"(profilenamespace getvariable ['GUI_BCG_RGB_G',0.51])",
		"(profilenamespace getvariable ['GUI_BCG_RGB_B',0.08])",
		1
	};
	colorBackgroundFocused[] = 
	{
		"(profilenamespace getvariable ['GUI_BCG_RGB_R',0.77])",
		"(profilenamespace getvariable ['GUI_BCG_RGB_G',0.51])",
		"(profilenamespace getvariable ['GUI_BCG_RGB_B',0.08])",
		1
	};
	colorBackground2[] = 
	{
		1,
		1,
		1,
		1
	};
	soundEnter[] = 
	{
		"\A3\ui_f\data\sound\RscButton\soundEnter",
		0.09,
		1
	};
	soundPush[] = 
	{
		"\A3\ui_f\data\sound\RscButton\soundPush",
		0.09,
		1
	};
	soundClick[] = 
	{
		"\A3\ui_f\data\sound\RscButton\soundClick",
		0.09,
		1
	};
	soundEscape[] = 
	{
		"\A3\ui_f\data\sound\RscButton\soundEscape",
		0.09,
		1
	};
	class Attributes
	{
		font = "RobotoCondensed";
		color = "#E5E5E5";
		align = "left";
		shadow = "true";
	};
	idc = -1;
	style = 0;
	default = 0;
	shadow = 1;
	w = 0.183825;
	h = "((((safezoneW / safezoneH) min 1.2) / 1.2) / 20)";
	textSecondary = "";
	colorSecondary[] = 
	{
		1,
		1,
		1,
		1
	};
	colorFocusedSecondary[] = 
	{
		1,
		1,
		1,
		1
	};
	color2Secondary[] = 
	{
		0.95,
		0.95,
		0.95,
		1
	};
	colorDisabledSecondary[] = 
	{
		1,
		1,
		1,
		0.25
	};
	sizeExSecondary = "(((((safezoneW / safezoneH) min 1.2) / 1.2) / 25) * 1)";
	fontSecondary = "RobotoCondensed";
	animTextureDefault = "\A3\ui_f\data\GUI\RscCommon\RscShortcutButton\normal_ca.paa";
	animTextureNormal = "\A3\ui_f\data\GUI\RscCommon\RscShortcutButton\normal_ca.paa";
	animTextureDisabled = "\A3\ui_f\data\GUI\RscCommon\RscShortcutButton\normal_ca.paa";
	animTextureOver = "\A3\ui_f\data\GUI\RscCommon\RscShortcutButton\over_ca.paa";
	animTextureFocused = "\A3\ui_f\data\GUI\RscCommon\RscShortcutButton\focus_ca.paa";
	animTexturePressed = "\A3\ui_f\data\GUI\RscCommon\RscShortcutButton\down_ca.paa";
	periodFocus = 1.2;
	periodOver = 0.8;
	period = 0.4;
	font = "RobotoCondensed";
	size = "(((((safezoneW / safezoneH) min 1.2) / 1.2) / 25) * 1)";
	sizeEx = "(((((safezoneW / safezoneH) min 1.2) / 1.2) / 25) * 1)";
	text = "";
	action = "";
	class AttributesImage
	{
		font = "RobotoCondensed";
		color = "#E5E5E5";
		align = "left";
	};
};
class RscShortcutButtonMain
{
	idc = -1;
	style = 0;
	default = 0;
	w = 0.313726;
	h = 0.104575;
	color[] = 
	{
		1,
		1,
		1,
		1
	};
	colorDisabled[] = 
	{
		1,
		1,
		1,
		0.25
	};
	class HitZone
	{
		left = 0;
		top = 0;
		right = 0;
		bottom = 0;
	};
	class ShortcutPos
	{
		left = 0.0145;
		top = "(((((safezoneW / safezoneH) min 1.2) / 1.2) / 20) - (((((safezoneW / safezoneH) min 1.2) / 1.2) / 25) * 1.2)) / 2";
		w = "(((((safezoneW / safezoneH) min 1.2) / 1.2) / 25) * 1.2) * (3/4)";
		h = "(((((safezoneW / safezoneH) min 1.2) / 1.2) / 25) * 1.2)";
	};
	class TextPos
	{
		left = "(((safezoneW / safezoneH) min 1.2) / 32) * 1.5";
		top = "(((((safezoneW / safezoneH) min 1.2) / 1.2) / 20)*2 - (((((safezoneW / safezoneH) min 1.2) / 1.2) / 25) * 1.2)) / 2";
		right = 0.005;
		bottom = 0;
	};
	animTextureNormal = "\A3\ui_f\data\GUI\RscCommon\RscShortcutButtonMain\normal_ca.paa";
	animTextureDisabled = "\A3\ui_f\data\GUI\RscCommon\RscShortcutButtonMain\disabled_ca.paa";
	animTextureOver = "\A3\ui_f\data\GUI\RscCommon\RscShortcutButtonMain\over_ca.paa";
	animTextureFocused = "\A3\ui_f\data\GUI\RscCommon\RscShortcutButtonMain\focus_ca.paa";
	animTexturePressed = "\A3\ui_f\data\GUI\RscCommon\RscShortcutButtonMain\down_ca.paa";
	animTextureDefault = "\A3\ui_f\data\GUI\RscCommon\RscShortcutButtonMain\normal_ca.paa";
	period = 0.5;
	font = "RobotoCondensed";
	size = "(((((safezoneW / safezoneH) min 1.2) / 1.2) / 25) * 1.2)";
	sizeEx = "(((((safezoneW / safezoneH) min 1.2) / 1.2) / 25) * 1.2)";
	text = "";
	action = "";
	class Attributes
	{
		font = "RobotoCondensed";
		color = "#E5E5E5";
		align = "left";
		shadow = "false";
	};
	class AttributesImage
	{
		font = "RobotoCondensed";
		color = "#E5E5E5";
		align = "false";
	};
};
class RscFrame
{
	type = 0;
	idc = -1;
	style = 64;
	shadow = 2;
	colorBackground[] = 
	{
		0,
		0,
		0,
		0
	};
	colorText[] = 
	{
		1,
		1,
		1,
		1
	};
	font = "RobotoCondensed";
	sizeEx = 0.02;
	text = "";
	x = 0;
	y = 0;
	w = 0.3;
	h = 0.3;
};
class RscSlider
{
	deletable = 0;
	fade = 0;
	access = 0;
	type = 3;
	style = 1024;
	color[] = 
	{
		1,
		1,
		1,
		0.8
	};
	colorActive[] = 
	{
		1,
		1,
		1,
		1
	};
	shadow = 0;
	x = 0;
	y = 0;
	w = 0.3;
	h = 0.025;
};
class IGUIBack
{
	type = 0;
	idc = 124;
	style = 128;
	text = "";
	colorText[] = 
	{
		0,
		0,
		0,
		0
	};
	font = "RobotoCondensed";
	sizeEx = 0;
	shadow = 0;
	x = 0.1;
	y = 0.1;
	w = 0.1;
	h = 0.1;
	colorbackground[] = 
	{
		"(profilenamespace getvariable ['IGUI_BCG_RGB_R',0])",
		"(profilenamespace getvariable ['IGUI_BCG_RGB_G',1])",
		"(profilenamespace getvariable ['IGUI_BCG_RGB_B',1])",
		"(profilenamespace getvariable ['IGUI_BCG_RGB_A',0.8])"
	};
};
class RscCheckBox
{
	idc = -1;
	type = 77;
	style = 0;
	checked = 0;
	x = "0.375 * safezoneW + safezoneX";
	y = "0.36 * safezoneH + safezoneY";
	w = "0.025 * safezoneW";
	h = "0.04 * safezoneH";
	color[] = 
	{
		1,
		1,
		1,
		0.7
	};
	colorFocused[] = 
	{
		1,
		1,
		1,
		1
	};
	colorHover[] = 
	{
		1,
		1,
		1,
		1
	};
	colorPressed[] = 
	{
		1,
		1,
		1,
		1
	};
	colorDisabled[] = 
	{
		1,
		1,
		1,
		0.2
	};
	colorBackground[] = 
	{
		0,
		0,
		0,
		0
	};
	colorBackgroundFocused[] = 
	{
		0,
		0,
		0,
		0
	};
	colorBackgroundHover[] = 
	{
		0,
		0,
		0,
		0
	};
	colorBackgroundPressed[] = 
	{
		0,
		0,
		0,
		0
	};
	colorBackgroundDisabled[] = 
	{
		0,
		0,
		0,
		0
	};
	textureChecked = "A3\Ui_f\data\GUI\RscCommon\RscCheckBox\CheckBox_checked_ca.paa";
	textureUnchecked = "A3\Ui_f\data\GUI\RscCommon\RscCheckBox\CheckBox_unchecked_ca.paa";
	textureFocusedChecked = "A3\Ui_f\data\GUI\RscCommon\RscCheckBox\CheckBox_checked_ca.paa";
	textureFocusedUnchecked = "A3\Ui_f\data\GUI\RscCommon\RscCheckBox\CheckBox_unchecked_ca.paa";
	textureHoverChecked = "A3\Ui_f\data\GUI\RscCommon\RscCheckBox\CheckBox_checked_ca.paa";
	textureHoverUnchecked = "A3\Ui_f\data\GUI\RscCommon\RscCheckBox\CheckBox_unchecked_ca.paa";
	texturePressedChecked = "A3\Ui_f\data\GUI\RscCommon\RscCheckBox\CheckBox_checked_ca.paa";
	texturePressedUnchecked = "A3\Ui_f\data\GUI\RscCommon\RscCheckBox\CheckBox_unchecked_ca.paa";
	textureDisabledChecked = "A3\Ui_f\data\GUI\RscCommon\RscCheckBox\CheckBox_checked_ca.paa";
	textureDisabledUnchecked = "A3\Ui_f\data\GUI\RscCommon\RscCheckBox\CheckBox_unchecked_ca.paa";
	tooltipColorText[] = 
	{
		1,
		1,
		1,
		1
	};
	tooltipColorBox[] = 
	{
		1,
		1,
		1,
		1
	};
	tooltipColorShade[] = 
	{
		0,
		0,
		0,
		0.65
	};
	soundEnter[] = 
	{
		"",
		0.1,
		1
	};
	soundPush[] = 
	{
		"",
		0.1,
		1
	};
	soundClick[] = 
	{
		"",
		0.1,
		1
	};
	soundEscape[] = 
	{
		"",
		0.1,
		1
	};
};
class RscTextCheckBox
{
	idc = -1;
	type = 7;
	style = 0;
	x = "0.375 * safezoneW + safezoneX";
	y = "0.36 * safezoneH + safezoneY";
	w = "0.025 * safezoneW";
	h = "0.04 * safezoneH";
	colorText[] = 
	{
		1,
		0,
		0,
		1
	};
	color[] = 
	{
		0,
		0,
		0,
		0
	};
	colorBackground[] = 
	{
		0,
		0,
		0,
		0
	};
	colorTextSelect[] = 
	{
		0,
		0.8,
		0,
		1
	};
	colorSelectedBg[] = 
	{
		"(profilenamespace getvariable ['GUI_BCG_RGB_R',0.77])",
		"(profilenamespace getvariable ['GUI_BCG_RGB_G',0.51])",
		"(profilenamespace getvariable ['GUI_BCG_RGB_B',0.08])",
		1
	};
	colorSelect[] = 
	{
		0,
		0,
		0,
		1
	};
	colorTextDisable[] = 
	{
		0.4,
		0.4,
		0.4,
		1
	};
	colorDisable[] = 
	{
		0.4,
		0.4,
		0.4,
		1
	};
	tooltipColorText[] = 
	{
		1,
		1,
		1,
		1
	};
	tooltipColorBox[] = 
	{
		1,
		1,
		1,
		1
	};
	tooltipColorShade[] = 
	{
		0,
		0,
		0,
		0.65
	};
	font = "RobotoCondensed";
	sizeEx = "(((((safezoneW / safezoneH) min 1.2) / 1.2) / 25) * 0.8)";
	rows = 1;
	columns = 1;
	strings[] = 
	{
		"UNCHECKED"
	};
	checked_strings[] = 
	{
		"CHECKED"
	};
};
class RscButtonMenu
{
	idc = -1;
	type = 16;
	style = "0x02 + 0xC0";
	default = 0;
	shadow = 0;
	x = 0;
	y = 0;
	w = 0.095589;
	h = 0.039216;
	animTextureNormal = "#(argb,8,8,3)color(1,1,1,1)";
	animTextureDisabled = "#(argb,8,8,3)color(1,1,1,1)";
	animTextureOver = "#(argb,8,8,3)color(1,1,1,1)";
	animTextureFocused = "#(argb,8,8,3)color(1,1,1,1)";
	animTexturePressed = "#(argb,8,8,3)color(1,1,1,1)";
	animTextureDefault = "#(argb,8,8,3)color(1,1,1,1)";
	colorBackground[] = 
	{
		0,
		0,
		0,
		0.8
	};
	colorBackgroundFocused[] = 
	{
		1,
		1,
		1,
		1
	};
	colorBackground2[] = 
	{
		0.75,
		0.75,
		0.75,
		1
	};
	color[] = 
	{
		1,
		1,
		1,
		1
	};
	colorFocused[] = 
	{
		0,
		0,
		0,
		1
	};
	color2[] = 
	{
		0,
		0,
		0,
		1
	};
	colorText[] = 
	{
		1,
		1,
		1,
		1
	};
	colorDisabled[] = 
	{
		1,
		1,
		1,
		0.25
	};
	textSecondary = "";
	colorSecondary[] = 
	{
		1,
		1,
		1,
		1
	};
	colorFocusedSecondary[] = 
	{
		0,
		0,
		0,
		1
	};
	color2Secondary[] = 
	{
		0,
		0,
		0,
		1
	};
	colorDisabledSecondary[] = 
	{
		1,
		1,
		1,
		0.25
	};
	sizeExSecondary = "(((((safezoneW / safezoneH) min 1.2) / 1.2) / 25) * 1)";
	fontSecondary = "PuristaLight";
	period = 1.2;
	periodFocus = 1.2;
	periodOver = 1.2;
	size = "(((((safezoneW / safezoneH) min 1.2) / 1.2) / 25) * 1)";
	sizeEx = "(((((safezoneW / safezoneH) min 1.2) / 1.2) / 25) * 1)";
	tooltipColorText[] = 
	{
		1,
		1,
		1,
		1
	};
	tooltipColorBox[] = 
	{
		1,
		1,
		1,
		1
	};
	tooltipColorShade[] = 
	{
		0,
		0,
		0,
		0.65
	};
	class TextPos
	{
		left = "0.25 * (((safezoneW / safezoneH) min 1.2) / 40)";
		top = "(((((safezoneW / safezoneH) min 1.2) / 1.2) / 25) - (((((safezoneW / safezoneH) min 1.2) / 1.2) / 25) * 1)) / 2";
		right = 0.005;
		bottom = 0;
	};
	class Attributes
	{
		font = "PuristaLight";
		color = "#E5E5E5";
		align = "left";
		shadow = "false";
	};
	class ShortcutPos
	{
		left = "5.25 * (((safezoneW / safezoneH) min 1.2) / 40)";
		top = 0;
		w = "1 * (((safezoneW / safezoneH) min 1.2) / 40)";
		h = "1 * ((((safezoneW / safezoneH) min 1.2) / 1.2) / 25)";
	};
	soundEnter[] = 
	{
		"\A3\ui_f\data\sound\RscButtonMenu\soundEnter",
		0.09,
		1
	};
	soundPush[] = 
	{
		"\A3\ui_f\data\sound\RscButtonMenu\soundPush",
		0.09,
		1
	};
	soundClick[] = 
	{
		"\A3\ui_f\data\sound\RscButtonMenu\soundClick",
		0.09,
		1
	};
	soundEscape[] = 
	{
		"\A3\ui_f\data\sound\RscButtonMenu\soundEscape",
		0.09,
		1
	};
};
class RscButtonMenuOK
{
	idc = 1;
	shortcuts[] = 
	{
		"0x00050000 + 0",
		28,
		57,
		156
	};
	default = 1;
	text = "OK";
	soundPush[] = 
	{
		"\A3\ui_f\data\sound\RscButtonMenuOK\soundPush",
		0.09,
		1
	};
};
class RscButtonMenuCancel
{
	idc = 2;
	shortcuts[] = 
	{
		"0x00050000 + 1"
	};
	text = "Cancel";
};
class RscControlsGroup
{
	deletable = 0;
	fade = 0;
	class VScrollbar
	{
		color[] = 
		{
			1,
			1,
			1,
			1
		};
		width = 0.021;
		autoScrollEnabled = 1;
	};
	class HScrollbar
	{
		color[] = 
		{
			1,
			1,
			1,
			1
		};
		height = 0.028;
	};
	class Controls
	{
	};
	type = 15;
	idc = -1;
	x = 0;
	y = 0;
	w = 1;
	h = 1;
	shadow = 0;
	style = 16;
};







class DCW_DIALOG
{
    idd = 5000;
    movingenable = false;
    duration = 10e10;

    class Controls
    {

         class DCW_BOX: IGUIBack
         {
          idc = -1;
          text = "";
          x = 0.390476 * safezoneW + safezoneX;
          y = 0.290476 * safezoneH + safezoneY;
          w = 0.236905 * safezoneW;
          h = 0.55 * safezoneH;
         };
         class DCW_FRAME: RscFrame
         {
          idc = -1;
          text = "";
          x = 0.390476 * safezoneW + safezoneX;
          y = 0.290476 * safezoneH + safezoneY;
          w = 0.236905 * safezoneW;
          h = 0.55 * safezoneH;
         };

         class DCW_BUTTONARTILLERY: RscButton
         {
          idc = -1;
          text = "$STR_DCW_buySupport_artillery";
          x = 0.4 * safezoneW + safezoneX;
          y = 0.5 * safezoneH + safezoneY;
          w = 0.22 * safezoneW;
          h = 0.0404761 * safezoneH;
          action = "closeDialog 0;_nil=[""Artillery"",300] remoteExec [""DCW_fnc_triggerSupport"",2]";
        };

        class DCW_BUTTONCAS: RscButton
         {
          idc = -1;
          text = "$STR_DCW_buySupport_cas";
          x = 0.4 * safezoneW + safezoneX;
          y = 0.45 * safezoneH + safezoneY;
          w = 0.22 * safezoneW;
          h = 0.0404761 * safezoneH;
          action = "closeDialog 0;_nil=[""CAS_Heli"",400] remoteExec [""DCW_fnc_triggerSupport"",2]";
        };
         class DCW_BUTTONAMMO: RscButton
         {
          idc = -1;
          text = "$STR_DCW_buySupport_ammo";
          x = 0.4 * safezoneW + safezoneX;
          y = 0.4 * safezoneH + safezoneY;
          w = 0.22 * safezoneW;
          h = 0.0404761 * safezoneH;
          action = "closeDialog 0;_nil=[""Drop"",100] remoteExec [""DCW_fnc_triggerSupport"",2]";
        };
         class DCW_BUTTONTRANSPORT: RscButton
         {
          idc = -1;
          text = "$STR_DCW_buySupport_transport";
          x = 0.4 * safezoneW + safezoneX;
          y = 0.35 * safezoneH + safezoneY;
          w = 0.22 * safezoneW;
          h = 0.0404761 * safezoneH;
          action = "closeDialog 0;_nil=[""Transport"",150] remoteExec [""DCW_fnc_triggerSupport"",2]";
        };
       
         class DCW_BUTTONUAV: RscButton
         {
          idc = -1;
          text = "$STR_DCW_buySupport_uav";
          x = 0.4 * safezoneW + safezoneX;
          y = 0.55 * safezoneH + safezoneY;
          w = 0.22 * safezoneW;
          h = 0.0404761 * safezoneH;
          action = "closeDialog 0;_nil=[""UAV"",1000] remoteExec [""DCW_fnc_triggerSupport"",2]";
        };


           class DCW_BUTTONVEHICLE: RscButton
         {
          idc = -1;
          text = "$STR_DCW_buySupport_vehiclePara";
          x = 0.4 * safezoneW + safezoneX;
          y = 0.6 * safezoneH + safezoneY;
          w = 0.22 * safezoneW;
          h = 0.0404761 * safezoneH;
          action = "closeDialog 0;_nil=[""vehicle"",150] remoteExec [""DCW_fnc_triggerSupport"",2]";
        };

        
           class DCW_BUTTONOUTPOST: RscButton
         {
          idc = -1;
          text = "$STR_DCW_buySupport_outpostBuilding";
          x = 0.4 * safezoneW + safezoneX;
          y = 0.65 * safezoneH + safezoneY;
          w = 0.22 * safezoneW;
          h = 0.0404761 * safezoneH;
          action = "closeDialog 0;_nil=[""buildingKit"",300] remoteExec [""DCW_fnc_triggerSupport"",2]";
        };


        class DCW_BUTTONNO: RscButton
        {
          idc = -1;
          text = "$STR_DCW_buySupport_back";
          x = 0.4 * safezoneW + safezoneX;
          y = 0.75 * safezoneH + safezoneY;
          w = 0.22 * safezoneW;
          h = 0.0404761 * safezoneH;
          action = "closeDialog 0;";
        };

        class DCW_TEXT: RscStructuredText
        {
         idc = 12345;
         text = "";
         x = 0.422618 * safezoneW + safezoneX;
         y = 0.3 * safezoneH + safezoneY;
         w = 0.171429 * safezoneW;
         h = 0.0404761 * safezoneH;
        };
       
      

    };



};

class CfgCommunicationMenu
{
	class Attack;
	class Medevac: Attack
	{
		text = "Medevac and reinforcement";
		expression = "MEDEVAC_State = ""map"";";
		icon = "\a3\ui_f\data\map\markers\nato\b_med.paa";
		removeAfterExpressionCall = 1;
	};

	class TransportParadrop
    {
        text = "Transport paradrop"; // Text displayed in the menu and in a notification
        submenu = "#USER:TRANSPORTPARADROP_MENU"; // Submenu opened upon activation (expression is ignored when submenu is not empty.)
        expression = "player call DCW_fnc_tranportParadrop"; // Code executed upon activation
        icon = "\a3\Ui_f\data\GUI\Cfg\CommunicationMenu\supplydrop_ca.paa"; // Icon displayed permanently next to the command menu
        cursor = "\a3\Ui_f\data\IGUI\Cfg\Cursors\iconCursorSupport_ca.paa"; // Custom cursor displayed when the item is selected
        enable = "1"; // Simple expression condition for enabling the item
       // removeAfterExpressionCall = 1; // 1 to remove the item after calling
    };

    	class OutpostBuildingKit
    {
        text = "Outpost building kit"; // Text displayed in the menu and in a notification
        expression = "[] spawn DCW_fnc_buildingKit"; // Code executed upon activation
        icon = "\a3\Ui_f\data\GUI\Cfg\CommunicationMenu\defend_ca.paa"; // Icon displayed permanently next to the command menu
        cursor = "\a3\Ui_f\data\IGUI\Cfg\Cursors\iconCursorSupport_ca.paa"; // Custom cursor displayed when the item is selected
        enable = "1"; // Simple expression condition for enabling the item
       // removeAfterExpressionCall = 1; // 1 to remove the item after calling
    };
};


class CfgNotifications
{

  class Default
  {
    title = ""; // Tile displayed as text on black background. Filled by arguments.
    iconPicture = ""; // Small icon displayed in left part. Colored by "color", filled by arguments.
    iconText = ""; // Short text displayed over the icon. Colored by "color", filled by arguments.
    description = ""; // Brief description displayed as structured text. Colored by "color", filled by arguments.
    color[] = {1,1,1,1}; // Icon and text color
    duration = 5; // How many seconds will the notification be displayed
    priority = 0; // Priority; higher number = more important; tasks in queue are selected by priority
    difficulty[] = {}; // Required difficulty settings. All listed difficulties has to be enabled
  };
 
  // Examples
  class TaskAssigned
  {
    title = "TASK ASSIGNED";
    iconPicture = "\A3\ui_f\data\map\mapcontrol\taskIcon_ca.paa";
    description = "%1";
    priority = 7;
  };

  //Score
  class ScoreAdded
  {
    title = "Score update";
    iconText = "%3%2";
    description = "%1";
    color[] = {1,1,1,1};
    priority = 7;
  };
};  
/*
  Author: 
    Bidass

  Version:
    0.9.3

  Description:
    Base building dialog

*/

class building_Dialog
{
    idd = 9999;
    movingEnabled = true;

    class controls
    {
        class building_rscPicture: RscPicture
        {
            idc = 1200;
            text = "#(argb,8,8,3)color(0.1,0.1,0.1,0.8)";
            x = 0.3 * safezoneW + safezoneX;
            y = 0.25 * safezoneH + safezoneY;
            w = 0.4 * safezoneW;
            h =  0.55 * safezoneH;
        };

        class building_buildList: RscListbox
        {
            idc = 1500;
            x = 0.31 * safezoneW + safezoneX;
            y = 0.27 * safezoneH + safezoneY;
            w = 0.370 * safezoneW;
            h = 0.43 * safezoneH;
            rowHeight = .12;
        };
		
        class building_okButton: RscButton
        {
            idc = 1600;
            text = "$STR_DCW_buildDialog_buy";
            x = 0.309 * safezoneW + safezoneX;
            y = 0.70 * safezoneH + safezoneY;
            w = 0.370 * safezoneW;
            h = 0.04 * safezoneH;
            action = "[] spawn DCW_fnc_affordObject";
        };
		
        class building_cancelButton: RscButton
        {
            idc = 1601;
            text = "$STR_DCW_buildDialog_cancel";
            x = 0.309 * safezoneW + safezoneX;
            y = 0.75 * safezoneH + safezoneY;
            w = 0.370 * safezoneW;
            h = 0.04 * safezoneH;
            action = "CloseDialog 0;";
        };

  };
};

class recruit_Dialog
{
    idd = 9999;
    movingEnabled = true;

    class controls
    {
        class building_rscPicture: RscPicture
        {
            idc = 1200;
            text = "#(argb,8,8,3)color(0.1,0.1,0.1,0.8)";
            x = 0.3 * safezoneW + safezoneX;
            y = 0.25 * safezoneH + safezoneY;
            w = 0.4 * safezoneW;
            h =  0.55 * safezoneH;
        };

        class building_buildList: RscListbox
        {
            idc = 1500;
            x = 0.31 * safezoneW + safezoneX;
            y = 0.27 * safezoneH + safezoneY;
            w = 0.370 * safezoneW;
            h = 0.43 * safezoneH;
            rowHeight = .12;
        };
		
        class building_okButton: RscButton
        {
            idc = 1600;
            text = "Купить";
            x = 0.309 * safezoneW + safezoneX;
            y = 0.70 * safezoneH + safezoneY;
            w = 0.370 * safezoneW;
            h = 0.04 * safezoneH;
            action = "[] spawn DCW_fnc_affordRecruit";
        };
		
        class building_cancelButton: RscButton
        {
            idc = 1601;
            text = "Отмена";
            x = 0.309 * safezoneW + safezoneX;
            y = 0.75 * safezoneH + safezoneY;
            w = 0.370 * safezoneW;
            h = 0.04 * safezoneH;
            action = "CloseDialog 0;";
        };

  };
};




class RESPAWN_DIALOG
{
    idd = 5002;
    movingenable = true;
    duration = 10e10;

    class Controls
    {

         class RESPAWNBOX: IGUIBack
         {
          idc = -1;
          text = "";
          x = 0.390476 * safezoneW + safezoneX;
          y = 0.290476 * safezoneH + safezoneY;
          w = 0.236905 * safezoneW;
          h = 0.385238 * safezoneH;
         };
         class RESPAWNFRAME: RscFrame
         {
          idc = -1;
          text = "$STR_DCW_respawn_respawnOptions";
          x = 0.390476 * safezoneW + safezoneX;
          y = 0.290476 * safezoneH + safezoneY;
          w = 0.236905 * safezoneW;
          h = 0.385238 * safezoneH;
         };
         
         class BUTTONRESPAWN_CAMP: RscButton
         {
          idc = 4101;
          text = "$STR_DCW_respawn_camp";
          x = 0.4 * safezoneW + safezoneX;
          y = 0.5 * safezoneH + safezoneY;
          w = 0.22 * safezoneW;
          h = 0.0404761 * safezoneH;
          action = "RESPAWN_CHOICE = ""camp"";closeDialog 0;";
        };

        class BUTTONRESPAWNBASE: RscButton
         {
          idc = 4102;
          text = "$STR_DCW_respawn_base";
          x = 0.4 * safezoneW + safezoneX;
          y = 0.45 * safezoneH + safezoneY;
          w = 0.22 * safezoneW;
          h = 0.0404761 * safezoneH;
          action = "RESPAWN_CHOICE = ""base"";closeDialog 0;";
        };
        
    };

};




////////////////////////////////////////////////////////
// GUI EDITOR OUTPUT START (by dugland, v1.063, #Wokemo)
////////////////////////////////////////////////////////


////////////////////////////////////////////////////////
// GUI EDITOR OUTPUT END
////////////////////////////////////////////////////////
#define GUI_GRID_X	(0)
#define GUI_GRID_Y	(0)
#define GUI_GRID_W	(0.025)
#define GUI_GRID_H	(0.04)
#define GUI_GRID_WAbs	(1)
#define GUI_GRID_HAbs	(1)


class PARAMETERS_DIALOG
{
    idd = 5001;
    movingenable = true;
    duration = 10e10;
    

    class Controls
    {

        
        
         class RscBox_1801: IGUIBack
         {
          moving = 1;	
          idc = 1801;
          text = "";
          x = -20 * GUI_GRID_W + GUI_GRID_X;
          y =  -3 * GUI_GRID_H;
          w = 28 * GUI_GRID_W;
          h = 27 * GUI_GRID_H;
         };
       
        class RscText_3333: RscText
        {
            idc = 3333;
            text = "DYNAMIC CIVIL WAR";
            sizeEx = .1;
            style = ST_CENTER;
            x = -20 * GUI_GRID_W + GUI_GRID_X;
            y = -2 * GUI_GRID_H;
            w = 28 * GUI_GRID_W;
            h = 2 * GUI_GRID_H;
        };

         class RscText_1002: RscText
        {
            idc = 1002;
            text = "$STR_DCW_configDialog_timeOfDay";
            x = -19 * GUI_GRID_W + GUI_GRID_X;
            y = 1 * GUI_GRID_H + GUI_GRID_Y;
            w = 12 * GUI_GRID_W;
            h = 1 * GUI_GRID_H;
        };
        class RscCombo_2100: RscCombo
        {
          idc = 2100;
          text = "$STR_DCW_configDialog_timeOfDay";
          x = -19 * GUI_GRID_W + GUI_GRID_X;
          y = 2 * GUI_GRID_H + GUI_GRID_Y;
          w = 12 * GUI_GRID_W;
          h = 1 * GUI_GRID_H;
          tooltip = "$STR_DCW_configDialog_timeOfDay";
        };
         class RscText_1003: RscText
        {
            idc = 1003;
            text = "$STR_DCW_configDialog_weather";
            x = -19 * GUI_GRID_W + GUI_GRID_X;
            y = 4 * GUI_GRID_H + GUI_GRID_Y;
            w = 12 * GUI_GRID_W;
            h = 1 * GUI_GRID_H;
        };
         class RscCombo_2101: RscCombo
        {
          idc = 2101;
          text = "$STR_DCW_configDialog_weather";
          x = -19 * GUI_GRID_W + GUI_GRID_X;
          y = 5 * GUI_GRID_H + GUI_GRID_Y;
          w = 12 * GUI_GRID_W;
          h = 1 * GUI_GRID_H;
          tooltip =  "$STR_DCW_configDialog_weather";
        };

        
     class RscText_1004: RscText
        {
            idc = 1004;
            text = "$STR_DCW_configDialog_enemyPerc";
            x = -19 * GUI_GRID_W + GUI_GRID_X;
            y = 7 * GUI_GRID_H + GUI_GRID_Y;
            w = 12 * GUI_GRID_W;
            h = 1 * GUI_GRID_H;
        };
       class RscCombo_2102: RscCombo
        {
          idc = 2102;
          text = "$STR_DCW_configDialog_enemyPerc" ;
          x = -19 * GUI_GRID_W + GUI_GRID_X;
          y = 8 * GUI_GRID_H + GUI_GRID_Y;
          w = 12 * GUI_GRID_W;
          h = 1 * GUI_GRID_H;
          tooltip = "$STR_DCW_configDialog_enemyPerc";
        };

        class RscText_1011: RscText
        {
            idc = 1011;
            text = "$STR_DCW_configDialog_friendlySide";
            x = -19 * GUI_GRID_W + GUI_GRID_X;
            y = 10 * GUI_GRID_H + GUI_GRID_Y;
            w = 12 * GUI_GRID_W;
            h = 1 * GUI_GRID_H;
        };
       class RscCombo_2111: RscCombo
        {
          idc = 2111;
          text = "$STR_DCW_configDialog_friendlySide";
          x = -19 * GUI_GRID_W + GUI_GRID_X;
          y = 11 * GUI_GRID_H + GUI_GRID_Y;
          w = 12 * GUI_GRID_W;
          h = 1 * GUI_GRID_H;
          tooltip = "$STR_DCW_configDialog_friendlySide";
        };

        class RscText_1005: RscText
        {
            idc = 1005;
            text = "$STR_DCW_configDialog_friendlyFaction";
            x = -19 * GUI_GRID_W + GUI_GRID_X;
            y = 13 * GUI_GRID_H + GUI_GRID_Y;
            w = 12 * GUI_GRID_W;
            h = 1 * GUI_GRID_H;
        };

       class RscCombo_2103: RscCombo
        {
          idc = 2103;
          text = "$STR_DCW_configDialog_friendlyFaction" ;
          x = -19 * GUI_GRID_W + GUI_GRID_X;
          y = 14 * GUI_GRID_H + GUI_GRID_Y;
          w = 12 * GUI_GRID_W;
          h = 1 * GUI_GRID_H;
          tooltip = "$STR_DCW_configDialog_friendlyFaction";
        };
        
        class RscText_1015: RscText
        {
            idc = 1015;
            text = "$STR_DCW_configDialog_resistanceFaction";
            x = -19 * GUI_GRID_W + GUI_GRID_X;
            y = 16 * GUI_GRID_H + GUI_GRID_Y;
            w = 12 * GUI_GRID_W;
            h = 1 * GUI_GRID_H;
        };

       class RscCombo_2113: RscCombo
        {
          idc = 2113;
          text = "$STR_DCW_configDialog_resistanceFaction";
          x = -19 * GUI_GRID_W + GUI_GRID_X;
          y = 17 * GUI_GRID_H + GUI_GRID_Y;
          w = 12 * GUI_GRID_W;
          h = 1 * GUI_GRID_H;
          tooltip = "$STR_DCW_configDialog_resistanceFaction";
        };


        class RscText_1006: RscText
        {
            idc = 1006;
            text = "$STR_DCW_configDialog_medevac";
            x = -3 * GUI_GRID_W + GUI_GRID_X;
            y = 16 * GUI_GRID_H + GUI_GRID_Y;
            w = 12 * GUI_GRID_W;
            h = 1 * GUI_GRID_H;
        };
       class RscCombo_2104: RscCheckbox
        {
          idc = 2104;
          x = -5 * GUI_GRID_W + GUI_GRID_X;
          y = 16 * GUI_GRID_H + GUI_GRID_Y;
          w = 1 * GUI_GRID_W;
          h = 1 * GUI_GRID_H;
          tooltip =  "$STR_DCW_configDialog_medevac" ;
        };

        class RscText_1007: RscText
        {
            idc = 1007;
            text ="$STR_DCW_configDialog_respawn";
            x = -3 * GUI_GRID_W + GUI_GRID_X;
            y = 17 * GUI_GRID_H + GUI_GRID_Y;
            w = 12 * GUI_GRID_W;
            h = 1 * GUI_GRID_H;
        };
       class RscCombo_2105: RscCheckbox
        {
          idc = 2105;
          x = -5 * GUI_GRID_W + GUI_GRID_X;
          y = 17 * GUI_GRID_H + GUI_GRID_Y;
          w = 1 * GUI_GRID_W;
          h = 1 * GUI_GRID_H;
          tooltip ="$STR_DCW_configDialog_respawn";
        };

        class RscText_1008: RscText
        {
            idc = 1008;
            text = "$STR_DCW_configDialog_arsenal";
            x = -3 * GUI_GRID_W + GUI_GRID_X;
            y = 18 * GUI_GRID_H + GUI_GRID_Y;
            w = 12 * GUI_GRID_W;
            h = 1 * GUI_GRID_H;
        };
       class RscCombo_2106: RscCheckbox
        {
          idc = 2106;
          x = -5 * GUI_GRID_W + GUI_GRID_X;
          y = 18 * GUI_GRID_H + GUI_GRID_Y;
          w = 1 * GUI_GRID_W;
          h = 1 * GUI_GRID_H;
          tooltip = "$STR_DCW_configDialog_arsenal";
        };

      class RscText_2121: RscText
        {
            idc = 2121;
            text = "$STR_DCW_configDialog_compound";
            x = -3 * GUI_GRID_W + GUI_GRID_X;
            y = 19 * GUI_GRID_H + GUI_GRID_Y;
            w = 12 * GUI_GRID_W;
            h = 1 * GUI_GRID_H;
        };
       class RscCombo_2122: RscCheckbox
        {
          idc = 2122;
          x = -5 * GUI_GRID_W + GUI_GRID_X;
          y = 19 * GUI_GRID_H + GUI_GRID_Y;
          w = 1 * GUI_GRID_W;
          h = 1 * GUI_GRID_H;
          tooltip = "$STR_DCW_configDialog_compound";
        };


       class RscText_1009: RscText
        {
            idc = 1009;
            text = "$STR_DCW_configDialog_enemySide" ;
            x = -5 * GUI_GRID_W + GUI_GRID_X;
            y = 1 * GUI_GRID_H + GUI_GRID_Y;
            w = 12 * GUI_GRID_W;
            h = 1 * GUI_GRID_H;
        };
       class RscCombo_2107: RscCombo
        {
          idc = 2107;
          text = "$STR_DCW_configDialog_enemySide";
          x = -5 * GUI_GRID_W + GUI_GRID_X;
          y = 2 * GUI_GRID_H + GUI_GRID_Y;
          w = 12 * GUI_GRID_W;
          h = 1 * GUI_GRID_H;
          tooltip = "$STR_DCW_configDialog_enemySide";
        };

       class RscText_1010: RscText
        {
            idc = 1010;
            text = "$STR_DCW_configDialog_enemyFaction";
            x = -5 * GUI_GRID_W + GUI_GRID_X;
            y = 4 * GUI_GRID_H + GUI_GRID_Y;
            w = 12 * GUI_GRID_W;
            h = 1 * GUI_GRID_H;
        };
       class RscCombo_2108: RscCombo
        {
          idc = 2108;
          text =  "$STR_DCW_configDialog_enemyFaction";
          x = -5 * GUI_GRID_W + GUI_GRID_X;
          y = 5 * GUI_GRID_H + GUI_GRID_Y;
          w = 12 * GUI_GRID_W;
          h = 1 * GUI_GRID_H;
          tooltip =  "$STR_DCW_configDialog_enemyFaction";
        };
       class RscText_1012: RscText
        {
            idc = 1012;
            text = "$STR_DCW_configDialog_civFaction";
            x = -5 * GUI_GRID_W + GUI_GRID_X;
            y = 7 * GUI_GRID_H + GUI_GRID_Y;
            w = 12 * GUI_GRID_W;
            h = 1 * GUI_GRID_H;
        };
       class RscCombo_2110: RscCombo
        {
          idc = 2110;
          text =  "$STR_DCW_configDialog_civFaction";
          x = -5 * GUI_GRID_W + GUI_GRID_X;
          y = 8 * GUI_GRID_H + GUI_GRID_Y;
          w = 12 * GUI_GRID_W;
          h = 1 * GUI_GRID_H;
          tooltip =  "$STR_DCW_configDialog_civFaction";
        };

        class RscText_1014: RscText
        {
            idc = 1014;
            text = "$STR_DCW_configDialog_numberRespawn"; 
            x = -5 * GUI_GRID_W + GUI_GRID_X;
            y = 10 * GUI_GRID_H + GUI_GRID_Y;
            w = 12 * GUI_GRID_W;
            h = 1 * GUI_GRID_H;
        };
       class RscCombo_2112: RscCombo
        {
          idc = 2112;
          text = "$STR_DCW_configDialog_numberRespawn";
          x = -5 * GUI_GRID_W + GUI_GRID_X;
          y = 11 * GUI_GRID_H + GUI_GRID_Y;
          w = 12 * GUI_GRID_W;
          h = 1 * GUI_GRID_H;
          tooltip = "$STR_DCW_configDialog_numberRespawn";
        };


        class Button_Submit_1000: RscButton
        {
          idc = 2222;
          text = "$STR_DCW_configDialog_nextButton" ;
          x = -19 * GUI_GRID_W + GUI_GRID_X;
          y = 22 * GUI_GRID_H + GUI_GRID_Y;
          w = 26 * GUI_GRID_W;
          h = 1 * GUI_GRID_H;
          action = "[] call DCW_fnc_saveAndGoToLoadoutDialog";
        };

        class RscButton_1601: RscButton
        {
          idc = 1601;
          text = "$STR_DCW_configDialog_chooseLocation"; 
          x = -5 * GUI_GRID_W + GUI_GRID_X;
          y = 13 * GUI_GRID_H + GUI_GRID_Y;
          w = 12 * GUI_GRID_W;
          h = 2 * GUI_GRID_H;
          action = "[] spawn DCW_fnc_chooseLocation";
        };
        

        class test_map: RscMapControl
        {
          idc = 122;
          text = "#(argb,8,8,3)color(1,1,1,1)";
          x = -21 * GUI_GRID_W + GUI_GRID_X;
          y = -8 * GUI_GRID_H + GUI_GRID_Y;
          w = 80 * GUI_GRID_W;
          h = 40 * GUI_GRID_H;
        };
    };
};





////////////////////////////////////////////////////////
// GUI EDITOR OUTPUT START (by dugland, v1.063, #Wokemo)
////////////////////////////////////////////////////////


////////////////////////////////////////////////////////
// GUI EDITOR OUTPUT END
////////////////////////////////////////////////////////
#define GUI_GRID_X	(0)
#define GUI_GRID_Y	(0)
#define GUI_GRID_W	(0.025)
#define GUI_GRID_H	(0.04) 
#define GUI_GRID_WAbs	(1)
#define GUI_GRID_HAbs	(1) 

class LOADOUT_DIALOG
{
    idd = 5002;
    movingenable = true;
    duration = 10e10;

    class Controls
    {

        ////////////////////////////////////////////////////////
        // GUI EDITOR OUTPUT START (by dugland, v1.063, #Vagiwy)
        ////////////////////////////////////////////////////////

        class RscText_3333: RscText
        {
          idc = 3333;
          style = 2;
          sizeEx = .1;
          text = "$STR_DCW_loadoutDialog_DCW" ;
          x = 3.5 * GUI_GRID_W + GUI_GRID_X;
          y = 0.5 * GUI_GRID_H + GUI_GRID_Y;
          w = 32 * GUI_GRID_W;
          h = 2 * GUI_GRID_H;
        };
        class RscText_4444: RscText
        {
          idc = 4444;
          style = 2;
          x = 6.35 * GUI_GRID_W + GUI_GRID_X;
          y = 18.08 * GUI_GRID_H + GUI_GRID_Y;
          w = 27.1515 * GUI_GRID_W;
          h = 1.29462 * GUI_GRID_H;
        };
        class DCW_BUTTON_1000: RscButton
        {
          idc = 1000;
          action = "[] call DCW_fnc_saveAndCloseConfigDialog";
          text = "$STR_DCW_loadoutDialog_startMissionButton" ; 
          x = 7 * GUI_GRID_W + GUI_GRID_X;
          y = 23.5 * GUI_GRID_H + GUI_GRID_Y;
          w = 26 * GUI_GRID_W;
          h = 1.5 * GUI_GRID_H;
        };
        class DCW_BUTTON_1001: RscButton
        {
          idc = 1001;
          action = "[""предыдущий""] call DCW_fnc_switchUnit;";
          text = "$STR_DCW_loadoutDialog_backButton" ;
          x = 0 * GUI_GRID_W + GUI_GRID_X;
          y = 20 * GUI_GRID_H + GUI_GRID_Y;
          w = 9 * GUI_GRID_W;
          h = 2 * GUI_GRID_H;
        };
        class DCW_BUTTON_1003: RscButton
        {
          idc = 1002;
          action = "[] call DCW_fnc_editloadout;";

          text = "$STR_DCW_loadoutDialog_editButton" ;
          x = 12 * GUI_GRID_W + GUI_GRID_X;
          y = 20 * GUI_GRID_H + GUI_GRID_Y;
          w = 16 * GUI_GRID_W;
          h = 2 * GUI_GRID_H;
        };
        class DCW_BUTTON_1002: RscButton
        {
          idc = 1003;
          action = "[""следующий""] call DCW_fnc_switchUnit;";

          text = "$STR_DCW_loadoutDialog_nextButton" ;
          x = 31 * GUI_GRID_W + GUI_GRID_X;
          y = 20 * GUI_GRID_H + GUI_GRID_Y;
          w = 9.5 * GUI_GRID_W;
          h = 2 * GUI_GRID_H;
        };
        ////////////////////////////////////////////////////////
        // GUI EDITOR OUTPUT END
        ////////////////////////////////////////////////////////

    };
};

class CfgFunctions
{
	class DCW
	{
		class DCWFunctions
		{
			tag = "DCW"; //Custom tag name
			requiredAddons[] = {"A3_Data_F"}; //Optional requirements of CfgPatches classes. When some addons are missing, functions won't be compiled.
		};

		class Behavior
		{	
			file = "DCW\functions\behavior";
			class actionCamp {};
			class addCivilianAction {};
			class addTorch {};
			class badGuyLoadout {};
			class camp {};
			class localChief {};
			class medic {};
			class mortarbombing {};
			class addActionFunctions {};
			class randomAnimation {};
			class shout {};
			class surrender {};
			class updateRep {};
		};

		class CutScene
		{	
			file = "DCW\functions\cutscene";
			class CamFollow {};
			class CompoundSecuredCutScene {};
		};

		
		class System
		{	
			file = "DCW\functions\system";
			class factionClasses {};
			class factionGetUnits {};
			class factionList {};
			class factionGetSupportUnits {};
			class getConfigVehicles {};
			class getCompoundStateLabel {};
			class getClusters {};
			class isInMarker {};
			class findBuildings {};
			class addMarker {};
			class deleteMarker {};
			class findNearestMarker {};
			class cachePut {};
			class showIndicator {};
			class talk {};
			class getVisibility {};
			class undercover {};
			class setCompoundState {};
			class setCompoundSupport {};
			class surrenderSystem {};
			class captured {};
			class getMarkerById {};
			class refreshMarkerStats {};
			class teleport {};
			class addAction {};
			class removeAction {};
			class allPlayers {};
			class fillClusters {};
			class conversation {};
			class showSubtitle {};
			class hideSubtitle {};
		};
			
		class Spawn
		{	
			file = "DCW\functions\spawn";
			class respawn {};
			class respawnDialog {};
			class spawnUnits {};
			class spawnAsEnemy {};
			class spawnchaser {};
			class spawnoutpost {};
			class spawnMeetingPoint {};
			class spawnCivil {};
			class spawnEnemy {};
			class spawnAircraft {};
			class spawnFriendlyOutpost {};
			class spawnMortar {};
			class spawnCars {};
			class spawnMainObjective {};
			class spawnSecondaryObjective {};
			class spawnConvoy {};
			class spawnPosition {};
			class spawnCrashSite {};
			class spawnDefendTask {};
			class spawnIED {};
			class spawnFriendly {};
			class spawncrate {};
			class spawnhumanitaryoutpost {};
			class SpawnObjects {};
			class spawnhumanitar {};
			class spawnSnipers {};
			class spawnSheep {};
			class spawnRandomEnemies {};
			class spawnRandomCivilian {};
			class spawnRandomCar {};
			class spawnChopper {};
			class spawnLoop {};
			class SpawnTank {};
		};

		class Patrol
		{	
			file = "DCW\functions\patrol";
			class enemyCompoundPatrol {};
			class civilianCompoundPatrol {};
			class simplePatrol {};
			class largePatrol {};
			class chase {};
			class aircraftPatrol {};
			class carPatrol {};
			class officerPatrol {};
			class civilianPatrol {};
			class gotomeeting {};
			class chopperpatrol {};
			class humanitarPatrol {};
			class patrolDistributeToHC {};
		};

	    class Objective
		{	
			file = "DCW\functions\objective";
			class getIntel {};
			class cache {};
			class hostage {};
			class success {};
			class failed {};
			class createtask {};
			class mainObjectiveIntel {};
			class compoundSecured {};
		};

	    class Handler
		{	
			file = "DCW\functions\handler";
			class HandleFiredNear {};
			class HandleDamaged {};
			class HandleKill {};
			class HandleAttacked {};
		};

		
	    class SupportUI
		{	
			file = "DCW\functions\supportui";
			class SupportInit {};
			class addSupportUi {};
			class UpdateScore {};
			class Afford {};
			class displaySupportUiDialog {};
			class DisplayScore {};
			class GetCrateItems {};
			class BuildingKit {};
			class TriggerSupport {};
			class vehicleLift {};
		};

		class Medical
		{	
			file = "DCW\functions\medical";
			class medicalInit{};
			class SpawnHelo {};
			class SpawnHeloCrew {};
			class SpawnHeloReplacement {};
			class HandleDamage {};
			class HandleKilled {};
			class heal {};
			class carry {};
			class chopperpath {};
			class calculateTimeToHeal {};
			class spawnHealEquipement {};
			class spawnObject {};
			class dropInHelo {};
			class help {};
			class removeFAKS {};
			class deleteMedevac {};
			class caller {};
			class FirstAid {};
			class injured {};
			class removeActionHeal {};
			class addActionHeal {};
			class resetState {};
			class resetStateAI {};
		};

		
		class Building
		{	
			file = "DCW\functions\building";
			class buildingDialog {};
			class affordObject {};
			class grabObject {};
			class placeObject {};
			class sellObject {};
			class addActionObject {};
			class recruitDialog {};
			class getUnitCost {};
			class affordRecruit {};
		};

	};
};

class CfgSentences
{
	class DCW
	{
		class LocalChief
		{
			file = "localchief\CfgSentences.bikb";
class Sentences
{
	class localChief_tellUsAllYouKnow	{ text = "$STR_DCW_voices_localChief_tellUsAllYouKnow"; speech[] = { "\DCW\voices\localchief\localChief_tellUsAllYouKnow" };	class Arguments {}; };
	class localChief_iDontKnow	{ text = "$STR_DCW_voices_localChief_iDontKnow"; speech[] = { "\DCW\voices\localchief\localChief_iDontKnow" };	class Arguments {}; };
	class localChief_noIdea	{ text = "$STR_DCW_voices_localChief_noIdea"; speech[] = { "\DCW\voices\localchief\localChief_noIdea" };	class Arguments {}; };
	class localChief_iWouldntCollaborate	{ text = "$STR_DCW_voices_localChief_iWouldntCollaborate"; speech[] = { "\DCW\voices\localchief\localChief_iWouldntCollaborate" };	class Arguments {}; };
	class localChief_securePositionFirst	{ text = "$STR_DCW_voices_localChief_securePositionFirst"; speech[] = { "\DCW\voices\localchief\localChief_securePositionFirst" };	class Arguments {}; };
	class teamLeader_isItPossibleToSetupBase	{ text = "$STR_DCW_voices_teamLeader_isItPossibleToSetupBase"; speech[] = { "\DCW\voices\localchief\teamLeader_isItPossibleToSetupBase" };	class Arguments {}; };
	class localChief_thisCampIsStillOccupied	{ text = "$STR_DCW_voices_localChief_thisCampIsStillOccupied"; speech[] = { "\DCW\voices\localchief\localChief_thisCampIsStillOccupied" };	class Arguments {}; };
	class localChief_youNeedMoreMoney	{ text = "$STR_DCW_voices_localChief_youNeedMoreMoney"; speech[] = { "\DCW\voices\localchief\localChief_youNeedMoreMoney" };	class Arguments {}; };
	class localChief_yourHelpIsWelcome	{ text = "$STR_DCW_voices_localChief_yourHelpIsWelcome"; speech[] = { "\DCW\voices\localchief\localChief_yourHelpIsWelcome" };	class Arguments {}; };
	class HQ_sendingTroops	{ text = "$STR_DCW_voices_HQ_sendingTroops"; speech[] = { "\DCW\voices\localchief\HQ_sendingTroops" };	class Arguments {}; };
	class localChief_thankYou	{ text = "$STR_DCW_voices_localChief_thankYou"; speech[] = { "\DCW\voices\localchief\localChief_thankYou" };	class Arguments {}; };
	class localChief_ourVillageDoesNotNeed	{ text = "$STR_DCW_voices_localChief_ourVillageDoesNotNeed"; speech[] = { "\DCW\voices\localchief\localChief_ourVillageDoesNotNeed" };	class Arguments {}; };
	class localChief_youMustImprove	{ text = "$STR_DCW_voices_localChief_youMustImprove"; speech[] = { "\DCW\voices\localchief\localChief_youMustImprove" };	class Arguments {}; };
	class teamLeader_wellProvideYou	{ text = "$STR_DCW_voices_teamLeader_wellProvideYou"; speech[] = { "\DCW\voices\localchief\teamLeader_wellProvideYou" };	class Arguments {}; };
	class teamLeader_aChopperIsComing	{ text = "$STR_DCW_voices_teamLeader_aChopperIsComing"; speech[] = { "\DCW\voices\localchief\teamLeader_aChopperIsComing" };	class Arguments {}; };
};

// Needed parameters.
class Arguments {};
class Special {};
startWithVocal[] = { hour };
startWithConsonant[] = { europe, university };
		};

        class Civilian
		{
			file = "Civilian\CfgSentences.bikb";
class Sentences
{
	class DCW_whatDoWeDo	{ text = "What do we do today?"; speech[] = { "\DCW\voices\1.ogg" };	class Arguments {}; };
};

// Needed parameters.
class Arguments {};
class Special {};
startWithVocal[] = { hour };
startWithConsonant[] = { europe, university };
		};

         class Medical
		{
			file = "Medical\CfgSentences.bikb";
class Sentences
{
	class DCW_whatDoWeDo	{ text = "What do we do today?"; speech[] = { "DCW\voices\1.ogg" };	class Arguments {}; };
};

// Needed parameters.
class Arguments {};
class Special {};
startWithVocal[] = { hour };
startWithConsonant[] = { europe, university };
		};
            
        class Support
		{
			file = "Support\CfgSentences.bikb";
class Sentences
{
	class whatDoWeDo	{ text = "What do we do today?"; speech[] = { "DCW\voices\1.ogg" };	class Arguments {}; };
};

// Needed parameters.
class Arguments {};
class Special {};
startWithVocal[] = { hour };
startWithConsonant[] = { europe, university };
		};

        class Objective
		{
			file = "Objective\CfgSentences.bikb";
class Sentences
{
	class DCW_whatDoWeDo	{ text = "What do we do today?"; speech[] = { "DCW\voices\1.ogg" };	class Arguments {}; };
};

// Needed parameters.
class Arguments {};
class Special {};
startWithVocal[] = { hour };
startWithConsonant[] = { europe, university };
		};
	};
};
   
class RscTitles {   
class RscStatusBar
{
        idd = -1;
        duration = 10e10;
        onLoad = "uiNamespace setVariable ['RscStatusBar', _this select 0];";
        fadein = 0;
        fadeout = 0;
        movingEnable = 0;
        objects[] = {};

      
 
        class controls
        {
                class statusBarText
                {
                        idc = 55554;
                        x = "safezoneX + safezoneW - 1.90";
                        y = "safezoneY + safezoneH - 0.063";
                        w = 1.38;
                        h = 0.06;
                        shadow = 2;
                        size = 0.030;
                        type = 13;
                        style = 2;
                        text = "";
 
                        class Attributes
                        {
                                align="center";
                                color = "#ffffff";
                        };
                };
        };
};

class RscCompoundStatus
{
        idd = -1;
        duration = 10e10;
        onLoad = "uiNamespace setVariable ['RscCompoundStatus', _this select 0];";
        fadein = 0;
        fadeout = 0;
        movingEnable = 0;
        objects[] = {};

      
 
        class controls
        {
                class statusBarText
                {
                        idc = 55222;
                        x = "safezoneX + safezoneW * 0.7";
                        y = "safezoneY + safezoneH * 0.4";
                        w = "0.22 * safezoneW";
                        h = "0.104761 * safezoneH";
                        shadow = 2;
                        size = 0.030;
                        type = 13;
                        style = 2;
                        text = "";
 
                        class Attributes
                        {
                                align="right";
                                color = "#ffffff";
                        };
                };
        };
};

};        


};
