// «Южный крест · Фронт» — стартовое окно выбора сторон и фракций (перенос из DCW «Гражданская война», окно 8841).
// Номера элементов (idc) те же, что в DCW: 2111 своя сторона, 2103 своя фракция, 2113 союзная, 2107 сторона противника,
// 2108 фракция противника, 2110 гражданские, 2100 время, 2101 погода, 2112 число возрождений, 2140 режим (ЧВК или отряд), 2102 доля занятых посёлков, 1601 место базы, 122 карта.
// Логика — sx\setup.sqf. Базовые классы берутся из игры (import), своих Rsc* миссия не объявляет.

import RscText;
import RscCombo;
import RscButton;
import RscMapControl;
import IGUIBack;

#define SXU_X(N) (N * (safezoneW * 0.024) + (safezoneX + safezoneW * 0.50))
#define SXU_Y(N) (N * (safezoneH * 0.035) + (safezoneY + safezoneH * 0.13))
#define SXU_W(N) (N * (safezoneW * 0.024))
#define SXU_H(N) (N * (safezoneH * 0.035))

#define SXU_LABEL(CLS,IDC,TXT,COL,ROW) class CLS: RscText { idc = IDC; text = TXT; x = SXU_X(COL); y = SXU_Y(ROW); w = SXU_W(12); h = SXU_H(1); }
#define SXU_COMBO(CLS,IDC,TIP,COL,ROW) class CLS: RscCombo { idc = IDC; tooltip = TIP; x = SXU_X(COL); y = SXU_Y(ROW); w = SXU_W(12); h = SXU_H(1); }

class SX_SETUP_DIALOG
{
    idd = 8841;
    movingEnable = 1;
    duration = 1e11;
    onLoad = "uiNamespace setVariable ['SX_setupDisplay', _this select 0]";

    class Controls
    {
        class Back: IGUIBack
        {
            idc = 1801;
            x = SXU_X(-20); y = SXU_Y(-3); w = SXU_W(28); h = SXU_H(27);
        };
        class Title: RscText
        {
            idc = 3333;
            text = "ЮЖНЫЙ КРЕСТ · ФРОНТ — выбор сторон";
            style = 2;
            sizeEx = "safezoneH * 0.035";
            x = SXU_X(-20); y = SXU_Y(-2); w = SXU_W(28); h = SXU_H(2);
        };

        // левая колонка: обстановка и свой лагерь
        SXU_LABEL(L_Time, 1002, "Время суток", -19, 1);
        SXU_COMBO(C_Time, 2100, "С какого часа начать (поверх параметра лобби)", -19, 2);
        SXU_LABEL(L_Weather, 1003, "Погода на старте", -19, 3);
        SXU_COMBO(C_Weather, 2101, "Начальная погода; дальше она меняется сама", -19, 4);
        SXU_LABEL(L_Side, 1011, "Ваша сторона", -19, 5);
        SXU_COMBO(C_Side, 2111, "За кого играет отряд: любая из трёх сторон", -19, 6);
        SXU_LABEL(L_Fac, 1005, "Ваша фракция", -19, 7);
        SXU_COMBO(C_Fac, 2103, "Облик и снаряжение вашего отряда и своих патрулей", -19, 8);
        SXU_LABEL(L_Ally, 1015, "Союзная фракция", -19, 9);
        SXU_COMBO(C_Ally, 2113, "Союзники в патрулях и на фронте", -19, 10);
        SXU_LABEL(L_Civ, 1012, "Гражданские", -19, 11);
        SXU_COMBO(C_Civ, 2110, "Облик мирных жителей", -19, 12);

        // правая колонка: противник и правила
        SXU_LABEL(L_ESide, 1009, "Сторона противника", -5, 1);
        SXU_COMBO(C_ESide, 2107, "Против кого воюете: любая другая сторона", -5, 2);
        SXU_LABEL(L_EFac, 1010, "Фракция противника", -5, 3);
        SXU_COMBO(C_EFac, 2108, "Облик и техника противника", -5, 4);
        SXU_LABEL(L_Third, 1013, "Третья сила", -5, 5);
        class T_Third: RscText
        {
            idc = 2120;
            text = "";
            x = SXU_X(-5); y = SXU_Y(6); w = SXU_W(12); h = SXU_H(1);
        };
        SXU_LABEL(L_Resp, 1014, "Возрождений на бойца", -5, 7);
        SXU_COMBO(C_Resp, 2112, "Сколько раз можно возродиться; больше пяти нельзя, сверх предела — поражение и откат к записи", -5, 8);
        SXU_LABEL(L_Mode, 1017, "Ваша группа", -5, 9);
        SXU_COMBO(C_Mode, 2140, "Группа, которой вы командуете: семь групп ССО со свободной игрой, ГУР МО с сюжетной линией, ЧВК Хансман", -5, 10);
        SXU_LABEL(L_Occ, 1016, "Посёлки противника", -5, 11);
        SXU_COMBO(C_Occ, 2102, "Доля посёлков, занятых противником на старте", -5, 12);

        class B_Location: RscButton
        {
            idc = 1601;
            text = "Место базы на карте";
            x = SXU_X(-5); y = SXU_Y(13); w = SXU_W(12); h = SXU_H(1);
            action = "[] spawn SX_fnc_setupChooseLocation";
        };
        class T_Status: RscText
        {
            idc = 2130;
            text = "";
            style = 16;
            lineSpacing = 1;
            x = SXU_X(-19); y = SXU_Y(14); w = SXU_W(26); h = SXU_H(6);
        };
        class B_Submit: RscButton
        {
            idc = 2222;
            text = "Начать войну";
            x = SXU_X(-19); y = SXU_Y(22); w = SXU_W(26); h = SXU_H(1);
            action = "[] call SX_fnc_setupSubmit";
        };

        // карта выбора места базы: спрятана, пока не нажата кнопка
        class Map: RscMapControl
        {
            idc = 122;
            x = "safezoneX + safezoneW * 0.02";
            y = "safezoneY + safezoneH * 0.02";
            w = "safezoneW * 0.96";
            h = "safezoneH * 0.96";
        };
    };
};

// Экран снаряжения перед боем (перенос LOADOUT_DIALOG из DCW «Гражданская война»): камера на бойце, «назад / вперёд» по
// бойцам отряда, «Снаряжение» — Арсенал на показанном бойце, «Начать» — в бой. Логика — sx\loadout.sqf (SX_fnc_prep*).
class SX_LOADOUT_DIALOG
{
    idd = 8842;
    movingEnable = 0;
    duration = 1e11;
    onLoad = "uiNamespace setVariable ['SX_prepDisplay', _this select 0]";

    class Controls
    {
        class Title: RscText
        {
            idc = 3333;
            style = 2;
            sizeEx = "safezoneH * 0.035";
            text = "ЮЖНЫЙ КРЕСТ · ФРОНТ — снаряжение отряда";
            x = "3.5 * (safezoneW * 0.024) + (safezoneX + safezoneW * 0.02)";
            y = "0.5 * (safezoneH * 0.035) + (safezoneY + safezoneH * 0.06)";
            w = "32 * (safezoneW * 0.024)";
            h = "2 * (safezoneH * 0.035)";
        };
        class UnitName: RscText
        {
            idc = 4444;
            style = 2;
            x = "6.35 * (safezoneW * 0.024) + (safezoneX + safezoneW * 0.02)";
            y = "18.08 * (safezoneH * 0.035) + (safezoneY + safezoneH * 0.06)";
            w = "27.15 * (safezoneW * 0.024)";
            h = "1.3 * (safezoneH * 0.035)";
        };
        class B_Prev: RscButton
        {
            idc = 1001;
            text = "< Предыдущий боец";
            action = "['prev'] call SX_fnc_prepSwitch";
            x = "0 * (safezoneW * 0.024) + (safezoneX + safezoneW * 0.02)";
            y = "20 * (safezoneH * 0.035) + (safezoneY + safezoneH * 0.06)";
            w = "9 * (safezoneW * 0.024)";
            h = "2 * (safezoneH * 0.035)";
        };
        class B_Edit: RscButton
        {
            idc = 1002;
            text = "Снаряжение (Арсенал)";
            action = "[] call SX_fnc_prepEdit";
            x = "12 * (safezoneW * 0.024) + (safezoneX + safezoneW * 0.02)";
            y = "20 * (safezoneH * 0.035) + (safezoneY + safezoneH * 0.06)";
            w = "16 * (safezoneW * 0.024)";
            h = "2 * (safezoneH * 0.035)";
        };
        class B_Next: RscButton
        {
            idc = 1003;
            text = "Следующий боец >";
            action = "['next'] call SX_fnc_prepSwitch";
            x = "31 * (safezoneW * 0.024) + (safezoneX + safezoneW * 0.02)";
            y = "20 * (safezoneH * 0.035) + (safezoneY + safezoneH * 0.06)";
            w = "9.5 * (safezoneW * 0.024)";
            h = "2 * (safezoneH * 0.035)";
        };
        class B_Start: RscButton
        {
            idc = 1000;
            text = "Начать";
            action = "[] call SX_fnc_prepStart";
            x = "7 * (safezoneW * 0.024) + (safezoneX + safezoneW * 0.02)";
            y = "23.5 * (safezoneH * 0.035) + (safezoneY + safezoneH * 0.06)";
            w = "26 * (safezoneW * 0.024)";
            h = "1.5 * (safezoneH * 0.035)";
        };
    };
};
