// Common controls are imported once in dialogs.hpp.

class A38_FieldRadio
{
    idd = 38100;
    movingEnable = 0;
    onLoad = "['INIT', _this select 0] call A38_fnc_sofRadioPanel";
    class controlsBackground
    {
        class Back: RscText
        {
            idc = -1;
            x = "safeZoneX + safeZoneW * 0.58";
            y = "safeZoneY + safeZoneH * 0.66";
            w = "safeZoneW * 0.39";
            h = "safeZoneH * 0.29";
            colorBackground[] = {0.035, 0.065, 0.065, 0.91};
        };
    };
    class controls
    {
        class Title: RscText
        {
            idc = 38101;
            text = "ПОЛЕВАЯ СЕТЬ ССО";
            x = "safeZoneX + safeZoneW * 0.592";
            y = "safeZoneY + safeZoneH * 0.67";
            w = "safeZoneW * 0.362";
            h = "safeZoneH * 0.035";
            colorText[] = {0.69, 0.91, 0.78, 1};
        };
        class Mode: RscCombo
        {
            idc = 38102;
            x = "safeZoneX + safeZoneW * 0.592";
            y = "safeZoneY + safeZoneH * 0.712";
            w = "safeZoneW * 0.248";
            h = "safeZoneH * 0.042";
            onLBSelChanged = "['MODE', ctrlParent (_this select 0)] call A38_fnc_sofRadioPanel";
        };
        class Frequency: RscEdit
        {
            idc = 38103;
            text = "78.6";
            x = "safeZoneX + safeZoneW * 0.852";
            y = "safeZoneY + safeZoneH * 0.712";
            w = "safeZoneW * 0.102";
            h = "safeZoneH * 0.042";
            colorBackground[] = {0.11, 0.17, 0.16, 1};
        };
        class Text: Frequency
        {
            idc = 38104;
            text = "";
            x = "safeZoneX + safeZoneW * 0.592";
            y = "safeZoneY + safeZoneH * 0.764";
            w = "safeZoneW * 0.362";
            h = "safeZoneH * 0.045";
        };
        class Help: RscStructuredText
        {
            idc = 38105;
            x = "safeZoneX + safeZoneW * 0.592";
            y = "safeZoneY + safeZoneH * 0.815";
            w = "safeZoneW * 0.362";
            h = "safeZoneH * 0.064";
        };
        class Send: RscButton
        {
            idc = 38106;
            text = "Передать";
            x = "safeZoneX + safeZoneW * 0.592";
            y = "safeZoneY + safeZoneH * 0.89";
            w = "safeZoneW * 0.17";
            h = "safeZoneH * 0.043";
            action = "['SEND', findDisplay 38100] call A38_fnc_sofRadioPanel";
        };
        class Close: Send
        {
            idc = 38107;
            text = "Закрыть";
            x = "safeZoneX + safeZoneW * 0.78";
            action = "closeDialog 0";
        };
    };
};
