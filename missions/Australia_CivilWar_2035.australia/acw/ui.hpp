class ACW_Text {
 type=0; idc=-1; style=0; font="PuristaMedium"; sizeEx="0.022 * safezoneH";
 colorText[]={0.91,0.94,0.95,1}; colorBackground[]={0,0,0,0}; text="";
 x=0; y=0; w=0.1; h=0.04; shadow=0;
};
class ACW_Structured: ACW_Text {
 type=13; size="0.020 * safezoneH";
 class Attributes {font="PuristaMedium";color="#E4ECF0";align="left";shadow=0;};
};
class ACW_Button {
 type=1; idc=-1; style=2; font="PuristaMedium"; sizeEx="0.019 * safezoneH";
 colorText[]={0.96,0.98,1,1}; colorDisabled[]={0.45,0.5,0.55,1};
 colorBackground[]={0.13,0.23,0.28,1}; colorBackgroundDisabled[]={0.08,0.11,0.14,1};
 colorBackgroundActive[]={0.17,0.36,0.4,1}; colorFocused[]={0.17,0.36,0.4,1};
 colorShadow[]={0,0,0,0}; colorBorder[]={0,0,0,0}; borderSize=0;
 offsetX=0;offsetY=0;offsetPressedX=0;offsetPressedY=0;
 soundEnter[]={"",0,1};soundPush[]={"",0,1};soundClick[]={"",0,1};soundEscape[]={"",0,1};
 x=0;y=0;w=0.1;h=0.04;text="";
};
class ACW_List {
 type=5; idc=-1; style=16; font="PuristaMedium"; sizeEx="0.019 * safezoneH";
 rowHeight="0.034 * safezoneH"; colorText[]={0.87,0.91,0.93,1};colorBackground[]={0.035,0.055,0.075,1};
 colorSelect[]={1,1,1,1};colorSelect2[]={1,1,1,1};colorSelectBackground[]={0.12,0.29,0.33,1};colorSelectBackground2[]={0.12,0.29,0.33,1};
 colorDisabled[]={0.4,0.4,0.4,1};colorScrollbar[]={0.3,0.7,0.7,1};period=0;maxHistoryDelay=1;
 soundSelect[]={"",0,1};tooltipColorText[]={1,1,1,1};tooltipColorBox[]={0,0,0,1};tooltipColorShade[]={0,0,0,0.9};
 class ListScrollBar {color[]={0.25,0.6,0.6,1};colorActive[]={0.3,0.8,0.8,1};colorDisabled[]={0.2,0.2,0.2,1};arrowEmpty="\A3\ui_f\data\gui\cfg\scrollbar\arrowEmpty_ca.paa";arrowFull="\A3\ui_f\data\gui\cfg\scrollbar\arrowFull_ca.paa";border="\A3\ui_f\data\gui\cfg\scrollbar\border_ca.paa";thumb="\A3\ui_f\data\gui\cfg\scrollbar\thumb_ca.paa";};
 x=0;y=0;w=0.1;h=0.1;
};
class ACW_Command {
 idd=8800;movingEnable=0;enableSimulation=1;
 onLoad="uiNamespace setVariable ['ACW_display',_this select 0]; [] call ACW_fnc_refreshUI";
 onUnload="uiNamespace setVariable ['ACW_display',displayNull]";
 class controlsBackground {
  class Panel: ACW_Text {x="safezoneX+safezoneW*0.10";y="safezoneY+safezoneH*0.10";w="safezoneW*0.80";h="safezoneH*0.80";colorBackground[]={0.025,0.038,0.052,0.98};};
  class Accent: ACW_Text {x="safezoneX+safezoneW*0.10";y="safezoneY+safezoneH*0.10";w="safezoneW*0.80";h="safezoneH*0.005";colorBackground[]={0.28,0.74,0.66,1};};
 };
 class controls {
  class Title: ACW_Text {text="ЮЖНЫЙ КРЕСТ / ПОЛЕВОЙ ШТАБ";font="PuristaBold";sizeEx="0.026*safezoneH";x="safezoneX+safezoneW*0.12";y="safezoneY+safezoneH*0.12";w="safezoneW*0.65";h="safezoneH*0.04";};
  class Balance: ACW_Text {idc=8801;x="safezoneX+safezoneW*0.12";y="safezoneY+safezoneH*0.17";w="safezoneW*0.75";h="safezoneH*0.035";sizeEx="0.019*safezoneH";};
  class Shop: ACW_Button {text="СНАБЖЕНИЕ";x="safezoneX+safezoneW*0.12";y="safezoneY+safezoneH*0.225";w="safezoneW*0.18";h="safezoneH*0.045";action="ACW_tab='shop'; [] call ACW_fnc_refreshUI";};
  class Ops: Shop {text="ОПЕРАЦИИ";x="safezoneX+safezoneW*0.31";action="ACW_tab='ops'; [] call ACW_fnc_refreshUI";};
  class Groups: Shop {text="ОТРЯДЫ";x="safezoneX+safezoneW*0.50";action="ACW_tab='groups'; [] call ACW_fnc_refreshUI";};
  class Campaign: Shop {text="КАМПАНИЯ";x="safezoneX+safezoneW*0.69";action="ACW_tab='campaign'; [] call ACW_fnc_refreshUI";};
  class Items: ACW_List {idc=8810;x="safezoneX+safezoneW*0.12";y="safezoneY+safezoneH*0.30";w="safezoneW*0.38";h="safezoneH*0.42";onLBSelChanged="['select'] call ACW_fnc_uiAction";};
  class Detail: ACW_Structured {idc=8811;x="safezoneX+safezoneW*0.52";y="safezoneY+safezoneH*0.30";w="safezoneW*0.35";h="safezoneH*0.42";};
  class Primary: ACW_Button {idc=8820;text="КУПИТЬ";x="safezoneX+safezoneW*0.12";y="safezoneY+safezoneH*0.745";w="safezoneW*0.24";h="safezoneH*0.05";action="['primary'] call ACW_fnc_uiAction";};
  class Secondary: Primary {idc=8821;text="";x="safezoneX+safezoneW*0.375";action="['secondary'] call ACW_fnc_uiAction";};
  class Third: Primary {idc=8822;text="";x="safezoneX+safezoneW*0.63";action="['third'] call ACW_fnc_uiAction";};
  class Footer: ACW_Text {text="Ctrl+F2 — штаб    Y — полный Zeus    Ctrl+Space — командование    Esc — закрыть";sizeEx="0.016*safezoneH";x="safezoneX+safezoneW*0.12";y="safezoneY+safezoneH*0.825";w="safezoneW*0.68";h="safezoneH*0.03";};
  class Close: ACW_Button {text="×";x="safezoneX+safezoneW*0.845";y="safezoneY+safezoneH*0.12";w="safezoneW*0.035";h="safezoneH*0.04";action="closeDialog 0";};
 };
};
