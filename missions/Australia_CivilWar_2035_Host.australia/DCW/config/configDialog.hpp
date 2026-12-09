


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
    idd=8841;
    movingenable = true;
    duration = 10e10;
    

    class Controls
    {

        
        
         class RscBox_1801: IGUIBack
         {
          moving = 1;	
          idc = 1801;
          text = "";
          x = "-20 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
          y = "-3 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
          w = "28 * (safezoneW*0.024)";
          h = "27 * (safezoneH*0.035)";
         };
       
        class RscText_3333: RscText
        {
            idc = 3333;
            text = "DYNAMIC CIVIL WAR / АВСТРАЛИЯ";
            sizeEx = "safezoneH*0.035";
            style = ST_CENTER;
            x = "-20 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
            y = "-2 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
            w = "28 * (safezoneW*0.024)";
            h = "2 * (safezoneH*0.035)";
        };

         class RscText_1002: RscText
        {
            idc = 1002;
            text = $STR_DCW_configDialog_timeOfDay;
            x = "-19 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
            y = "1 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
            w = "12 * (safezoneW*0.024)";
            h = "1 * (safezoneH*0.035)";
        };
        class RscCombo_2100: RscCombo
        {
          idc = 2100;
          text = $STR_DCW_configDialog_timeOfDay;
          x = "-19 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
          y = "2 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
          w = "12 * (safezoneW*0.024)";
          h = "1 * (safezoneH*0.035)";
          tooltip = $STR_DCW_configDialog_timeOfDay;
        };
         class RscText_1003: RscText
        {
            idc = 1003;
            text = $STR_DCW_configDialog_weather;
            x = "-19 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
            y = "4 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
            w = "12 * (safezoneW*0.024)";
            h = "1 * (safezoneH*0.035)";
        };
         class RscCombo_2101: RscCombo
        {
          idc = 2101;
          text = $STR_DCW_configDialog_weather;
          x = "-19 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
          y = "5 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
          w = "12 * (safezoneW*0.024)";
          h = "1 * (safezoneH*0.035)";
          tooltip =  $STR_DCW_configDialog_weather;
        };

        
     class RscText_1004: RscText
        {
            idc = 1004;
            text = $STR_DCW_configDialog_enemyPerc;
            x = "-19 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
            y = "7 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
            w = "12 * (safezoneW*0.024)";
            h = "1 * (safezoneH*0.035)";
        };
       class RscCombo_2102: RscCombo
        {
          idc = 2102;
          text = $STR_DCW_configDialog_enemyPerc ;
          x = "-19 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
          y = "8 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
          w = "12 * (safezoneW*0.024)";
          h = "1 * (safezoneH*0.035)";
          tooltip = $STR_DCW_configDialog_enemyPerc;
        };

        class RscText_1011: RscText
        {
            idc = 1011;
            text = $STR_DCW_configDialog_friendlySide;
            x = "-19 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
            y = "10 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
            w = "12 * (safezoneW*0.024)";
            h = "1 * (safezoneH*0.035)";
        };
       class RscCombo_2111: RscCombo
        {
          idc = 2111;
          text = $STR_DCW_configDialog_friendlySide;
          x = "-19 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
          y = "11 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
          w = "12 * (safezoneW*0.024)";
          h = "1 * (safezoneH*0.035)";
          tooltip = $STR_DCW_configDialog_friendlySide;
        };

        class RscText_1005: RscText
        {
            idc = 1005;
            text = $STR_DCW_configDialog_friendlyFaction;
            x = "-19 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
            y = "13 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
            w = "12 * (safezoneW*0.024)";
            h = "1 * (safezoneH*0.035)";
        };

       class RscCombo_2103: RscCombo
        {
          idc = 2103;
          text = $STR_DCW_configDialog_friendlyFaction ;
          x = "-19 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
          y = "14 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
          w = "12 * (safezoneW*0.024)";
          h = "1 * (safezoneH*0.035)";
          tooltip = $STR_DCW_configDialog_friendlyFaction;
        };
        
        class RscText_1015: RscText
        {
            idc = 1015;
            text = $STR_DCW_configDialog_resistanceFaction;
            x = "-19 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
            y = "16 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
            w = "12 * (safezoneW*0.024)";
            h = "1 * (safezoneH*0.035)";
        };

       class RscCombo_2113: RscCombo
        {
          idc = 2113;
          text = $STR_DCW_configDialog_resistanceFaction;
          x = "-19 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
          y = "17 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
          w = "12 * (safezoneW*0.024)";
          h = "1 * (safezoneH*0.035)";
          tooltip = $STR_DCW_configDialog_resistanceFaction;
        };


        class RscText_1006: RscText
        {
            idc = 1006;
            text = $STR_DCW_configDialog_medevac;
            x = "-3 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
            y = "16 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
            w = "12 * (safezoneW*0.024)";
            h = "1 * (safezoneH*0.035)";
        };
       class RscCombo_2104: RscCheckbox
        {
          idc = 2104;
          x = "-5 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
          y = "16 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
          w = "1 * (safezoneW*0.024)";
          h = "1 * (safezoneH*0.035)";
          tooltip =  $STR_DCW_configDialog_medevac ;
        };

        class RscText_1007: RscText
        {
            idc = 1007;
            text =$STR_DCW_configDialog_respawn;
            x = "-3 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
            y = "17 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
            w = "12 * (safezoneW*0.024)";
            h = "1 * (safezoneH*0.035)";
        };
       class RscCombo_2105: RscCheckbox
        {
          idc = 2105;
          x = "-5 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
          y = "17 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
          w = "1 * (safezoneW*0.024)";
          h = "1 * (safezoneH*0.035)";
          tooltip =$STR_DCW_configDialog_respawn;
        };

        class RscText_1008: RscText
        {
            idc = 1008;
            text = $STR_DCW_configDialog_arsenal;
            x = "-3 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
            y = "18 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
            w = "12 * (safezoneW*0.024)";
            h = "1 * (safezoneH*0.035)";
        };
       class RscCombo_2106: RscCheckbox
        {
          idc = 2106;
          x = "-5 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
          y = "18 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
          w = "1 * (safezoneW*0.024)";
          h = "1 * (safezoneH*0.035)";
          tooltip = $STR_DCW_configDialog_arsenal;
        };

      class RscText_2121: RscText
        {
            idc = 2121;
            text = $STR_DCW_configDialog_compound;
            x = "-3 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
            y = "19 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
            w = "12 * (safezoneW*0.024)";
            h = "1 * (safezoneH*0.035)";
        };
       class RscCombo_2122: RscCheckbox
        {
          idc = 2122;
          x = "-5 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
          y = "19 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
          w = "1 * (safezoneW*0.024)";
          h = "1 * (safezoneH*0.035)";
          tooltip = $STR_DCW_configDialog_compound;
        };


       class RscText_1009: RscText
        {
            idc = 1009;
            text = $STR_DCW_configDialog_enemySide ;
            x = "-5 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
            y = "1 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
            w = "12 * (safezoneW*0.024)";
            h = "1 * (safezoneH*0.035)";
        };
       class RscCombo_2107: RscCombo
        {
          idc = 2107;
          text = $STR_DCW_configDialog_enemySide;
          x = "-5 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
          y = "2 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
          w = "12 * (safezoneW*0.024)";
          h = "1 * (safezoneH*0.035)";
          tooltip = $STR_DCW_configDialog_enemySide;
        };

       class RscText_1010: RscText
        {
            idc = 1010;
            text = $STR_DCW_configDialog_enemyFaction;
            x = "-5 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
            y = "4 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
            w = "12 * (safezoneW*0.024)";
            h = "1 * (safezoneH*0.035)";
        };
       class RscCombo_2108: RscCombo
        {
          idc = 2108;
          text =  $STR_DCW_configDialog_enemyFaction;
          x = "-5 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
          y = "5 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
          w = "12 * (safezoneW*0.024)";
          h = "1 * (safezoneH*0.035)";
          tooltip =  $STR_DCW_configDialog_enemyFaction;
        };
       class RscText_1012: RscText
        {
            idc = 1012;
            text = $STR_DCW_configDialog_civFaction;
            x = "-5 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
            y = "7 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
            w = "12 * (safezoneW*0.024)";
            h = "1 * (safezoneH*0.035)";
        };
       class RscCombo_2110: RscCombo
        {
          idc = 2110;
          text =  $STR_DCW_configDialog_civFaction;
          x = "-5 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
          y = "8 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
          w = "12 * (safezoneW*0.024)";
          h = "1 * (safezoneH*0.035)";
          tooltip =  $STR_DCW_configDialog_civFaction;
        };

        class RscText_1014: RscText
        {
            idc = 1014;
            text = $STR_DCW_configDialog_numberRespawn; 
            x = "-5 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
            y = "10 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
            w = "12 * (safezoneW*0.024)";
            h = "1 * (safezoneH*0.035)";
        };
       class RscCombo_2112: RscCombo
        {
          idc = 2112;
          text = $STR_DCW_configDialog_numberRespawn;
          x = "-5 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
          y = "11 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
          w = "12 * (safezoneW*0.024)";
          h = "1 * (safezoneH*0.035)";
          tooltip = $STR_DCW_configDialog_numberRespawn;
        };


        class Button_Submit_1000: RscButton
        {
          idc = 2222;
          text = $STR_DCW_configDialog_nextButton ;
          x = "-19 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
          y = "22 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
          w = "26 * (safezoneW*0.024)";
          h = "1 * (safezoneH*0.035)";
          action = "[] call DCW_fnc_saveAndGoToLoadoutDialog";
        };

        class RscButton_1601: RscButton
        {
          idc = 1601;
          text = $STR_DCW_configDialog_chooseLocation; 
          x = "-5 * (safezoneW*0.024) + (safezoneX+safezoneW*0.50)";
          y = "13 * (safezoneH*0.035) + (safezoneY+safezoneH*0.13)";
          w = "12 * (safezoneW*0.024)";
          h = "2 * (safezoneH*0.035)";
          action = "[] spawn DCW_fnc_chooseLocation";
        };
        

        class test_map: RscMapControl
        {
          idc = 122;
          text = "#(argb,8,8,3)color(1,1,1,1)";
          x = "safezoneX+safezoneW*0.02";
          y = "safezoneY+safezoneH*0.02";
          w = "safezoneW*0.96";
          h = "safezoneH*0.96";
        };
    };
};

