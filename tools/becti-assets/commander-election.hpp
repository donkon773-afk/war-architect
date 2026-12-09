class WarArchitectBectiElection {
 idd=88210;movingEnable=0;enableSimulation=1;
 class controlsBackground {
  class Background:NeroOPShopText {x="safeZoneX+.31*safeZoneW";y="safeZoneY+.25*safeZoneH";w=".38*safeZoneW";h=".5*safeZoneH";colorBackground[]={.035,.045,.03,.98};};
 };
 class controls {
  class Title:NeroOPShopText {x="safeZoneX+.33*safeZoneW";y="safeZoneY+.28*safeZoneH";w=".34*safeZoneW";h=".045*safeZoneH";text="ГОЛОСОВАНИЕ ЗА КОМАНДИРА";sizeEx=".026*safeZoneH";};
  class Candidates:NeroOPShopList {idc=88211;x="safeZoneX+.34*safeZoneW";y="safeZoneY+.35*safeZoneH";w=".32*safeZoneW";h=".22*safeZoneH";};
  class Status:NeroOPShopText {idc=88212;style=16;x="safeZoneX+.34*safeZoneW";y="safeZoneY+.59*safeZoneH";w=".32*safeZoneW";h=".065*safeZoneH";sizeEx=".018*safeZoneH";text="Выберите кандидата. Голосование длится 10 секунд.";};
  class Vote:NeroOPShopButton {idc=88213;x="safeZoneX+.34*safeZoneW";y="safeZoneY+.68*safeZoneH";w=".15*safeZoneW";h=".04*safeZoneH";text="Отдать голос";onButtonClick="['VOTE'] call NeroOP_fnc_bectiElectionUI;";};
  class Close:NeroOPShopButton {x="safeZoneX+.51*safeZoneW";y="safeZoneY+.68*safeZoneH";w=".15*safeZoneW";h=".04*safeZoneH";text="Закрыть";onButtonClick="closeDialog 0;";};
 };
};
