params ["_stage","_convoyDone","_portClear","_intel","_escortDone","_fireDone","_atBase","_countdownDone","_airborne","_planeAlive"];
if (_stage >= 4 && {!_planeAlive}) exitWith {-1};
switch _stage do {
 case 1: {if (_convoyDone) then {2} else {1}};
 case 2: {if (_portClear && {_intel}) then {3} else {2}};
 case 3: {if (_escortDone) then {4} else {3}};
 case 4: {if (_fireDone && {_atBase}) then {5} else {4}};
 case 5: {if (_airborne) then {6} else {5}};
 default {_stage};
}
