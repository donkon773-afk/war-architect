class Header
{
	gameType =  Coop;	// Game type
	minPlayers =  1;	// minimum number of players the mission supports
	maxPlayers = 12;	// commander plus eleven lobby slots
};  

disabledAI= 0;
enableDebugConsole = 1; // local host and logged-in administrators
zeusCompositionScriptLevel = 2; // allow composition attributes and init scripts for the host's Zeus
allowFunctionsLog = 1;
author = "Bidass (Dynamic Civil War); Australia adaptation: War Architect"; 
briefing = 0;
briefingName = "Австралия 2035: Южный крест — Превосходство";
onLoadName = "Австралия 2035: Южный крест — Превосходство";
onLoadMission = "Динамический фронт, ликвидация командования, воздух и снабжение";
loadScreen = "images\loadscreen01.jpg";  
overviewPicture = "images\loadscreen02.jpg";  
overviewText = "Выберите фракции и снаряжение отряда в оригинальном меню DCW. Союзники удерживают запад Австралии. Победа: контроль 70% карты, истощение противника 70%, ликвидация всех трёх командиров и 11 ключевых объектов. Конечные ресурсы баз, грузовики снабжения, лагеря, воздушные бои, поддержка, модовая техника и полный Zeus. 1 игрок-хозяин и 11 слотов ИИ.";
overviewTextLocked = "Выберите фракции и снаряжение отряда в оригинальном меню DCW. Союзники удерживают запад Австралии. Победа: контроль 70% карты, истощение противника 70%, ликвидация всех трёх командиров и 11 ключевых объектов. Конечные ресурсы баз, грузовики снабжения, лагеря, воздушные бои, поддержка, модовая техника и полный Zeus. 1 игрок-хозяин и 11 слотов ИИ.";
wreckManagerMode = 2; 
wreckRemovalMinTime = 12;   
wreckRemovalMaxTime = 13;  
wreckLimit = 15;  
// Hosted mode uses DCW's MPRespawn handlers, ticket setup and registered base/camp positions.
respawn = 3;
respawnDelay = 5;
respawnTemplates[] = {"MenuPosition","Tickets"};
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
// Standalone scenario: no prerequisite campaign/profile key is required to play.
keys[] = {};
keysLimit = 0;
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



#include "config\missionParameters.hpp"
#include "functions\supportui\Defines.hpp"
#include "functions\supportui\buySupports.hpp" 
#include "functions\supportui\notification.hpp" 
#include "functions\building\buildingDialog.hpp"
#include "functions\building\recruitDialog.hpp"
#include "config\respawn.hpp"   
#include "config\configDialog.hpp"  
#include "config\loadoutDialog.hpp"  
#include "functions\CfgFunctions.hpp"
#include "voices\CfgSentences.hpp"
   
class RscTitles {   
  #include "functions\supportui\statusBar.hpp"  
};        

