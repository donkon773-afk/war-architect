/* Include after acw/ui.hpp in description.ext. Only mission controls; no mod config overrides. */
class ACW_ZeusEdit: ACW_Text {
    type=2; style=0; canModify=1; autocomplete="";
    colorBackground[]={0.07,0.11,0.15,1}; colorSelection[]={0.15,0.45,0.5,1};
    colorDisabled[]={0.4,0.4,0.4,1}; sizeEx="0.020*safezoneH";
};
class ACW_ZeusText: ACW_Text {lineSpacing=1;};
class ACW_ZeusProp {
    idd=8950; movingEnable=0; enableSimulation=1;
    onLoad="['LOAD',_this select 0] call ACW_fnc_zeusPropDialog";
    onUnload="uiNamespace setVariable ['ACW_zeusPropTarget',objNull]";
    class controlsBackground {
        class Panel: ACW_Text {x="safezoneX+safezoneW*0.27";y="safezoneY+safezoneH*0.15";w="safezoneW*0.46";h="safezoneH*0.70";colorBackground[]={0.025,0.038,0.052,1};};
        class Accent: Panel {h="safezoneH*0.005";colorBackground[]={0.28,0.74,0.66,1};};
    };
    class controls {
        class Title: ACW_ZeusText {idc=8960;text="ZEUS / СВОЙСТВА ПРЕДМЕТА";font="PuristaBold";x="safezoneX+safezoneW*0.29";y="safezoneY+safezoneH*0.17";w="safezoneW*0.42";h="safezoneH*0.06";sizeEx="0.020*safezoneH";style=16;};
        class XLabel: ACW_Text {text="X · восток, м";x="safezoneX+safezoneW*0.29";y="safezoneY+safezoneH*0.25";w="safezoneW*0.16";h="safezoneH*0.04";};
        class XValue: ACW_ZeusEdit {idc=8951;x="safezoneX+safezoneW*0.47";y="safezoneY+safezoneH*0.25";w="safezoneW*0.23";h="safezoneH*0.04";};
        class YLabel: XLabel {text="Y · север, м";y="safezoneY+safezoneH*0.31";};
        class YValue: XValue {idc=8952;y="safezoneY+safezoneH*0.31";};
        class ZLabel: XLabel {text="Высота над землёй, м";y="safezoneY+safezoneH*0.37";sizeEx="0.017*safezoneH";};
        class ZValue: XValue {idc=8953;y="safezoneY+safezoneH*0.37";};
        class DirLabel: XLabel {text="Направление, 0–360°";y="safezoneY+safezoneH*0.43";sizeEx="0.018*safezoneH";};
        class DirValue: XValue {idc=8954;y="safezoneY+safezoneH*0.43";};
        class DamageLabel: XLabel {text="Повреждение, 0–1";y="safezoneY+safezoneH*0.49";sizeEx="0.018*safezoneH";};
        class DamageValue: XValue {idc=8955;y="safezoneY+safezoneH*0.49";};
        class Simulation: ACW_Button {idc=8956;text="Симуляция: включена";x="safezoneX+safezoneW*0.29";y="safezoneY+safezoneH*0.55";w="safezoneW*0.20";h="safezoneH*0.045";sizeEx="0.017*safezoneH";action="['SIM',findDisplay 8950] call ACW_fnc_zeusPropDialog";};
        class Invulnerable: Simulation {idc=8957;text="Неуязвимость: нет";x="safezoneX+safezoneW*0.51";action="['INVUL',findDisplay 8950] call ACW_fnc_zeusPropDialog";};
        class Status: ACW_ZeusText {idc=8959;text="0 — целый предмет, 1 — уничтожение. Координаты указаны в метрах.";x="safezoneX+safezoneW*0.29";y="safezoneY+safezoneH*0.62";w="safezoneW*0.41";h="safezoneH*0.10";style=16;sizeEx="0.017*safezoneH";};
        class Apply: ACW_Button {idc=8958;text="ПРИМЕНИТЬ";x="safezoneX+safezoneW*0.29";y="safezoneY+safezoneH*0.76";w="safezoneW*0.20";h="safezoneH*0.05";action="[] call ACW_fnc_zeusPropApply";};
        class Cancel: Apply {idc=8961;text="ОТМЕНА";x="safezoneX+safezoneW*0.51";action="closeDialog 0";};
    };
};
