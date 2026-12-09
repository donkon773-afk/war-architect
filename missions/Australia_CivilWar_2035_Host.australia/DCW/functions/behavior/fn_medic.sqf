/*
  Author: 
    Bidass

  Version:
    0.9.3

  Description:
    Add all the actions affected to the compound's medic.

  Parameters:
    0: OBJECT - unit

  Returns:
    OBJECT - unit 
*/
_this remoteExec ["RemoveAllActions",0];

_this setVariable["DCW_Medic",true];
_this setUnitTrait ["Medic",true];

removeGoggles _this;
removeHeadgear _this;

_this stop true;

//Heal action
[_this, ["<t color='#cd8700'>Исцели меня и мою команду! (45 баллов/3 часа)</t>",{
    params["_medic","_unit","_action"];
    if !([GROUP_PLAYERS,45] call DCW_fnc_afford) exitWith {false};

    [_unit,"Не могли бы вы исцелить меня и мою команду ?", false] call DCW_fnc_talk;
    [_medic,"Хорошо, я осмотрю тебя...", false] call DCW_fnc_talk;

    if (!isMultiplayer) then {
        skipTime 3;
    };

    _medic removeAction _action;

    { 
        _x setDamage 0; 
        _x setFatigue 0; 
        if (ACE_ENABLED) then {
        	if (!isNil "ace_medical_treatment_fnc_fullHealLocal") then {[_x] remoteExec ["ace_medical_treatment_fnc_fullHealLocal",_x];}; // ACE 3.13+ name
        };
    } foreach units (group (_unit));

    [_medic , "medic"] remoteExec ["playActionNow"];
    sleep 1;
    [_medic,"Вы и ваша команда должны идти лучше.", false] call DCW_fnc_talk;

},nil,1.5,false,true,"","true",3,false,""]] remoteExec ["addAction"];
