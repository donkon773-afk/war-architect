if(!isNil "ACW_war")exitWith{["SUPPORT"]call ACW_fnc_baseServices;};
/*
  Author: 
    Bidass

  Version:
    0.9.3

  Description:
    Display the dialog for choosing the type of vehicle needed

  Parameters:
    0: OBJECT - unit

*/

private["_ok","_ctrlList"];
_ok = createDialog "DCW_DIALOG";
disableSerialization;