/* Hosted campaign settings. Existing original DCW mechanics remain the local population layer. */
ACW_warConfig=createHashMapFromArray [
 // strategicInterval: seconds between attempts to open a battle on the front (was 180: slightly fewer attacks).
 ["controlRequired",70],["exhaustRequired",70],["tick",5],["strategicInterval",240],
 ["physicalBattleLimit",2],["aircraftLimit",6],["sectorGarrisonLimit",3],
 ["baseLimit",4],["campLimit",8],["baseCapacity",600],["baseInitial",300],
 ["logisticsCargo",250],["hqCapacity",4000],["serviceSeconds",20],
 ["suppressionOfficer",900],["suppressionGeneral",1500],["captureSeconds",60],
 // Share of battles opened on the front near the player rather than somewhere on the map (was 0.75).
 ["nearBattleBias",0.6],
 // Air war: one automatic sortie per side at a time, not more often than airInterval, only against a located
 // target; at most ambientAircraftLimit such aircraft in the air; a sortie turns home after airSortieSeconds.
 ["airInterval",600],["ambientAircraftLimit",3],["airSortieSeconds",480],
 // Suppression of air defence: launch range limits of anti-radiation missiles, shots per sortie, pylons used.
 ["seadLaunchMax",18000],["seadLaunchMin",5000],["seadSalvo",2],["seadArmPylons",4],
 // Missile defence: an interceptor that passes within this distance of a cruise missile gets its chance.
 ["interceptRadius",180],
 // Draw distance (fn_viewDistance): on foot and in ground vehicles 7 km of view; in aircraft and through a drone camera the maximum.
 // The player's own video settings do not limit these values.
 ["viewGround",7000],["objectsGround",2400],["viewZeus",7000],["objectsZeus",3500],["viewAir",10000],["objectsAir",10000]
];
ACW_supportTypes=[
 ["mortar","Миномётный огонь",70,4500,6,"mortar",false],
 ["artillery","Артиллерийский налёт",150,18000,8,"artillery",false],
 ["mlrs","Залп РСЗО",280,32000,6,"mlrs",false],
 ["bombs","Авиационные бомбы",240,40000,2,"cas",true],
 ["rockets","Авиационные ракеты",200,40000,1,"cas",true]
];
