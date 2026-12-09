// @ MP CLIENT and Single-player:
if (isDedicated) exitWith {};
// passed from random.sqf

private ["_veh","_arrayNum","_num1Element","_num2Element","_num3Element"];

_veh = _this select 0;
_num1 = _this select 1;
_num2 = _this select 2;
_num3 = _this select 3;

sleep 0.25;

_arrayNum = [  // count: 10
	"\pook_SA8\data\_nums\n0.paa",
	"\pook_SA8\data\_nums\n1.paa",
	"\pook_SA8\data\_nums\n2.paa",
	"\pook_SA8\data\_nums\n3.paa",
	"\pook_SA8\data\_nums\n4.paa",
	"\pook_SA8\data\_nums\n5.paa",
	"\pook_SA8\data\_nums\n6.paa",
	"\pook_SA8\data\_nums\n7.paa",
	"\pook_SA8\data\_nums\n8.paa",
	"\pook_SA8\data\_nums\n9.paa"
];


_num1Element = _arrayNum select _num1;
_veh setObjectTextureGlobal [8,_num1Element];

_num2Element = _arrayNum select _num2;
_veh setObjectTextureGlobal [9,_num2Element];

_num3Element = _arrayNum select _num3;
_veh setObjectTextureGlobal [10,_num3Element];

