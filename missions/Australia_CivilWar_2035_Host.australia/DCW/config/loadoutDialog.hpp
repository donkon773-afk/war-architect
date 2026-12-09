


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
    idd=8842;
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
          sizeEx = "safezoneH*0.035";
          text = $STR_DCW_loadoutDialog_DCW ;
          x = "3.5 * (safezoneW*0.024) + (safezoneX+safezoneW*0.02)";
          y = "0.5 * (safezoneH*0.035) + (safezoneY+safezoneH*0.06)";
          w = "32 * (safezoneW*0.024)";
          h = "2 * (safezoneH*0.035)";
        };
        class RscText_4444: RscText
        {
          idc = 4444;
          style = 2;
          x = "6.35 * (safezoneW*0.024) + (safezoneX+safezoneW*0.02)";
          y = "18.08 * (safezoneH*0.035) + (safezoneY+safezoneH*0.06)";
          w = "27.1515 * (safezoneW*0.024)";
          h = "1.29462 * (safezoneH*0.035)";
        };
        class DCW_BUTTON_1000: RscButton
        {
          idc = 1000;
          action = "[] call DCW_fnc_saveAndCloseConfigDialog";
          text = $STR_DCW_loadoutDialog_startMissionButton ; 
          x = "7 * (safezoneW*0.024) + (safezoneX+safezoneW*0.02)";
          y = "23.5 * (safezoneH*0.035) + (safezoneY+safezoneH*0.06)";
          w = "26 * (safezoneW*0.024)";
          h = "1.5 * (safezoneH*0.035)";
        };
        class DCW_BUTTON_1001: RscButton
        {
          idc = 1001;
          action = "[""prev""] call DCW_fnc_switchUnit;";
          text = $STR_DCW_loadoutDialog_backButton ;
          x = "0 * (safezoneW*0.024) + (safezoneX+safezoneW*0.02)";
          y = "20 * (safezoneH*0.035) + (safezoneY+safezoneH*0.06)";
          w = "9 * (safezoneW*0.024)";
          h = "2 * (safezoneH*0.035)";
        };
        class DCW_BUTTON_1003: RscButton
        {
          idc = 1002;
          action = "[] call DCW_fnc_editloadout;";

          text = $STR_DCW_loadoutDialog_editButton ;
          x = "12 * (safezoneW*0.024) + (safezoneX+safezoneW*0.02)";
          y = "20 * (safezoneH*0.035) + (safezoneY+safezoneH*0.06)";
          w = "16 * (safezoneW*0.024)";
          h = "2 * (safezoneH*0.035)";
        };
        class DCW_BUTTON_1002: RscButton
        {
          idc = 1003;
          action = "[""next""] call DCW_fnc_switchUnit;";

          text = $STR_DCW_loadoutDialog_nextButton ;
          x = "31 * (safezoneW*0.024) + (safezoneX+safezoneW*0.02)";
          y = "20 * (safezoneH*0.035) + (safezoneY+safezoneH*0.06)";
          w = "9.5 * (safezoneW*0.024)";
          h = "2 * (safezoneH*0.035)";
        };
        ////////////////////////////////////////////////////////
        // GUI EDITOR OUTPUT END
        ////////////////////////////////////////////////////////

    };
};
