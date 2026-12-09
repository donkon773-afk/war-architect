/* Own exactly one player entry. Never erase ACE, MCC or another addon's actions. */
params [["_unit",objNull,[objNull]]];
if(isNull _unit || {!hasInterface} || {_unit!=player} || {!isServer})exitWith{false};
private _owned=(actionIDs _unit)select{((_unit actionParams _x)param[2,""])isEqualTo "ACW_HQ"};
if(count _owned>1)then{{_unit removeAction _x;}forEach(_owned select[1]);};
private _id=_owned param[0,-1];
if(_id<0)then{
 _id=_unit addAction["<t color='#55D9BE'>Полевой штаб [Ctrl+F2]</t>",{[]call ACW_fnc_openUI;},"ACW_HQ",1.5,false,true,"","alive _this && {missionNamespace getVariable['ACW_uiReady',false]} && {!(_this getVariable['dcw_surrender_action',false])} && {lifeState _this!='INCAPACITATED'}"];
};
_unit setVariable["ACW_hqAction",_id];
true
