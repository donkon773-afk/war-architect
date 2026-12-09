if (is3DEN) exitWith {};
private ["_v","_i","_P","_g"];
_v = _this select 0;

/** _i = missionNamespace getVariable ["SoVj", false];
if !(_i) then {
	missionNamespace setVariable ['SoVj', true, true];
	pook_SOV_pitchbank = compile preprocessFileLineNumbers "\pook_SovAF\scripts\fsetpitch.sqf";
	pook_SOV_getpb = compile preprocessFileLineNumbers "\pook_SovAF\scripts\frotate.sqf";
};  **/

_P = _v getVariable ["SoVp", -10];  // 'disabled' = -1

if (_P < -1) then {
	_v setVariable ["SoVp", 150, true];
};

sleep 3;
while {alive _v} do {
	_P = _v getVariable "SoVp";

	_g = _v animationPhase "pullUpGear"; // only if gear is not down
	if (_g == 1) then {
		if ((getPos _v select 2) < _P) then {  // altitude < pullup indicator setting
			_v vehicleRadio "Pook_SOV_BB";
		};
	};
	sleep 3;

};

