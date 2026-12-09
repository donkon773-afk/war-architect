/*
  Author: 
    Bidass

  Version:
    0.9.3

  Description:
    Add action to object spawned

*/

params["_object"];

_object addAction [
	'<t color="#ffffff">Продать</t>',
	{[_this select 0, _this select 1] call DCW_fnc_sellObject;}
	,nil,2.5,false,true,"","true",20,false,""];

_object addAction [
	'<t color="#ffffff">Захватить</t>',
	{
		[_this select 0, _this select 1] call DCW_fnc_grabObject;
	},nil,2.5,false,true,"","true",20,false,""];

_object addAction [
	'<t color="#ffffff">Сменить</t>',
	{
		(_this select 0) enableSimulation false;
		(_this select 0) setDir (getDir(_this select 0) + 5);
	},nil,1,false,false,"","true",20,false,""];

_object addAction [
	'<t color="#ffffff">Поднять</t>',
	{
		(_this select 0) enableSimulation false;
		_pos = getPos(_this select 0);
		_pos set [2,((_pos select 2) + 0.2)];
		(_this select 0) setPosATL _pos;
	},nil,1,false,false,"","true",20,false,""];
	
_object addAction [
	'<t color="#ffffff">Опустить</t>',
	{
		(_this select 0) enableSimulation false;
		_pos = getPos(_this select 0);
		_pos set [2,((_pos select 2) - 0.2)];
		(_this select 0) setPos _pos;
	},nil,1,false,false,"","true",20,false,""];


