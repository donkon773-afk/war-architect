/*
  Author: 
    Bidass

  Version:
    0.9.3

  Description:
    Display the score UI at the bottom of the screen.
	Executed on player's computer

*/

if (isNull player) exitWith{false;};
if(dialog || {!isNull findDisplay 312})exitWith{("ACW_DCW_StatusBar"call BIS_fnc_rscLayer)cutText["","PLAIN"];false};
 

private _points = DCW_SCORE;
private _colorChaser = "";
private _labelChaser = "";
private _statusUnd = "";
private _colorUnd = "";

// Undercover status
if (player getVariable["DCW_undercover",false]) then{
	_statusUnd = "Скрытый";
	_colorUnd = "#2f9581";
	if (player getVariable["DCW_watched",false]) then{
		_statusUnd = "Видимый";
		_colorUnd = "#e0923a";
	};
}else{
	_statusUnd = "Не активный";
	_colorUnd = "#e46b6b";
};

("ACW_DCW_StatusBar" call BIS_fnc_rscLayer) cutRsc ["ACW_DCW_StatusBar","PLAIN"];	
disableSerialization;
	((uiNamespace getVariable "ACW_DCW_StatusBar")displayCtrl 55554) ctrlSetStructuredText
parseText format ["<t shadow='1' shadowColor='#000000' color='#FFFFFF'>Очки : %1 баллов <t color='#cd8700'>|</t> Состав : <t color='#229999'>%2</t>/<t color='#FF0000'>%3</t>/<t color='#000000'>%4</t>/<t>%5</t> <t color='#cd8700'>|</t> Жизни : %6 <t color='#cd8700'>|</t> Прикрытие : <t color='%7'>%8</t> <t color='#cd8700'>|</t> Репутация : %9/100</t>",_points,STAT_COMPOUND_SECURED,STAT_COMPOUND_BASTION,STAT_COMPOUND_MASSACRED,STAT_COMPOUND_TOTAL,if (REMAINING_RESPAWN <= -1) then {"∞"} else {REMAINING_RESPAWN},_colorUnd,_statusUnd,STAT_SUPPORT];