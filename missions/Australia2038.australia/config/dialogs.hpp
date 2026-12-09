import RscText;
import RscStructuredText;
import RscListBox;
import RscButton;
import RscEdit;
import RscCombo;
import RscControlsGroup;

class A38_Terminal
{
    idd = 38000;
    movingEnable = 0;
    class controlsBackground
    {
        class Back: RscText
        {
            idc = -1;
            x = "safeZoneX + safeZoneW * 0.14";
            y = "safeZoneY + safeZoneH * 0.12";
            w = "safeZoneW * 0.72";
            h = "safeZoneH * 0.76";
            colorBackground[] = {0.05, 0.07, 0.08, 0.92};
        };
    };
    class controls
    {
        class Title: RscText
        {
            idc = 38001;
            x = "safeZoneX + safeZoneW * 0.15";
            y = "safeZoneY + safeZoneH * 0.13";
            w = "safeZoneW * 0.53";
            h = "safeZoneH * 0.04";
            colorText[] = {0.92, 0.8, 0.45, 1};
            text = "";
        };
        class Balance: RscText {
            idc = 38005; x = "safeZoneX + safeZoneW * 0.69"; y = "safeZoneY + safeZoneH * 0.13";
            w = "safeZoneW * 0.16"; h = "safeZoneH * 0.04"; style = 1;
            colorText[] = {0.64,0.88,0.75,1}; text = "";
        };
        class TabOps: RscButton {
            idc = 38021; x = "safeZoneX + safeZoneW * 0.15"; y = "safeZoneY + safeZoneH * 0.185";
            w = "safeZoneW * 0.132"; h = "safeZoneH * 0.045"; text = "Операции";
            action = "['OPS'] call A38_fnc_terminalTab";
        };
        class TabBuy: TabOps {idc = 38022; x = "safeZoneX + safeZoneW * 0.292"; text = "Снабжение"; action = "['BUY'] call A38_fnc_terminalTab";};
        class TabBuild: TabOps {idc = 38023; x = "safeZoneX + safeZoneW * 0.434"; text = "Строительство"; action = "['BUILD'] call A38_fnc_terminalTab";};
        class TabTravel: TabOps {idc = 38024; x = "safeZoneX + safeZoneW * 0.576"; text = "Переброска"; action = "['TRAVEL'] call A38_fnc_terminalTab";};
        class TabServices: TabOps {idc = 38025; x = "safeZoneX + safeZoneW * 0.718"; text = "Штаб"; action = "['HQ'] call A38_fnc_terminalTab";};
        class SearchLabel: RscText {
            idc = 38008; x = "safeZoneX + safeZoneW * 0.15"; y = "safeZoneY + safeZoneH * 0.245";
            w = "safeZoneW * 0.065"; h = "safeZoneH * 0.04"; text = "Поиск";
        };
        class Search: RscEdit {
            idc = 38004; x = "safeZoneX + safeZoneW * 0.215"; y = "safeZoneY + safeZoneH * 0.245";
            w = "safeZoneW * 0.255"; h = "safeZoneH * 0.04"; text = "";
            tooltip = "Поиск задания или модели техники; пустая строка — весь список";
            onKeyUp = "if ((uiNamespace getVariable ['A38_TERM_MODE', 'OPS']) == 'HQ') then {uiNamespace setVariable ['A38_TERM_GRID', ctrlText (_this select 0)]; [] call A38_fnc_terminalSelect;} else {uiNamespace setVariable ['A38_TERM_SEARCH', toLower ctrlText (_this select 0)]; [] call A38_fnc_terminalFill;}; false";
        };
        class StatusFilter: RscCombo {
            idc = 38006; x = "safeZoneX + safeZoneW * 0.48"; y = "safeZoneY + safeZoneH * 0.245";
            w = "safeZoneW * 0.37"; h = "safeZoneH * 0.04";
            onLBSelChanged = "uiNamespace setVariable ['A38_TERM_FILTER', _this select 1]; [] call A38_fnc_terminalFill";
        };
        class List: RscListBox
        {
            idc = 38002;
            x = "safeZoneX + safeZoneW * 0.15";
            y = "safeZoneY + safeZoneH * 0.30";
            w = "safeZoneW * 0.32";
            h = "safeZoneH * 0.46";
            onLBSelChanged = "[] call A38_fnc_terminalSelect";
            onLBDblClick = "[1] call A38_fnc_terminalButton";
        };
        class Details: RscControlsGroup
        {
            idc = 38007;
            x = "safeZoneX + safeZoneW * 0.48";
            y = "safeZoneY + safeZoneH * 0.30";
            w = "safeZoneW * 0.37";
            h = "safeZoneH * 0.46";
            class HScrollbar {height = 0;};
            class controls {
                class Info: RscStructuredText {
                    idc = 38003; x = 0; y = 0;
                    w = "safeZoneW * 0.355"; h = "safeZoneH * 0.46";
                    colorBackground[] = {0, 0, 0, 0.3};
                };
            };
        };
        class B1: RscButton
        {
            idc = 38011;
            x = "safeZoneX + safeZoneW * 0.15";
            y = "safeZoneY + safeZoneH * 0.8";
            w = "safeZoneW * 0.11";
            h = "safeZoneH * 0.05";
            text = "";
            action = "[1] call A38_fnc_terminalButton";
        };
        class B2: B1 { idc = 38012; x = "safeZoneX + safeZoneW * 0.27"; action = "[2] call A38_fnc_terminalButton"; };
        class B3: B1 { idc = 38013; x = "safeZoneX + safeZoneW * 0.39"; action = "[3] call A38_fnc_terminalButton"; };
        class B4: B1 { idc = 38014; x = "safeZoneX + safeZoneW * 0.51"; action = "[4] call A38_fnc_terminalButton"; };
        class B5: B1 { idc = 38015; x = "safeZoneX + safeZoneW * 0.63"; action = "[5] call A38_fnc_terminalButton"; };
        class Close: B1 { idc = 38019; x = "safeZoneX + safeZoneW * 0.75"; w = "safeZoneW * 0.1"; text = "Закрыть"; action = "closeDialog 0"; };
    };
};
