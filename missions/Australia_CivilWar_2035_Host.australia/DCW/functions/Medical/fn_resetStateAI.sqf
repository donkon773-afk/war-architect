// Reset all the unit's specific states
// Corrected player rating
if (rating _this < 0) then {
	_this addRating ((-(rating _this)) + 1000);
};

// Preserve mod/Zeus/mission actions; remove only DCW medical actions below.
detach _this;
_this setDamage 0;
_this enableAI "ALL";
_this stop false;
_this setCaptive false;
_this setUnconscious false;
if (vehicle _this == _this) then {
	[_this,""] remoteExec["switchMove"];
};
_this call DCW_fnc_removeActionHeal;
[_this,"DCW_fnc_carry"] call DCW_fnc_removeAction; 
_this setVariable["DCW_fnc_carry",-1,true];
_this setVariable["DCW_unit_injured",false,true];
_this setVariable["DCW_unit_dragged",false,true];
_this setVariable["DCW_healer",objNull,true];
deleteMarker (_this getVariable["DCW_marker_injured",""]);

// Restore unit health
if (ACE_ENABLED) then {
	if (!isNil "ace_medical_treatment_fnc_fullHealLocal") then {[_this] remoteExec ["ace_medical_treatment_fnc_fullHealLocal",_this];}; // ACE 3.13+ name; the old one no longer exists
};
	
_this setskill 1;
_this setUnitAbility 1;
_this allowFleeing 0;
_this setskill ["aimingAccuracy", 1];
_this setskill ["aimingShake", 1];
_this setskill ["aimingSpeed", 1];
_this setskill ["spotDistance", 1];
_this setskill ["spotTime", 1];
_this setskill ["commanding", 1];
_this setskill ["courage", 1];
_this setskill ["general", 1];
_this setskill ["reloadSpeed", 1];

// Replace only handlers owned by DCW; ACE retains its own damage processing.
private _old=_this getVariable["DCW_medicalDamageEH",-1];
if(_old>=0)then{_this removeEventHandler["HandleDamage",_old];};
if(!ACE_ENABLED)then{_this setVariable["DCW_medicalDamageEH",_this addEventHandler["HandleDamage",{_this call DCW_fnc_handleDamage}]];};
private _oldKilled=_this getVariable["DCW_medicalKilledEH",-1];
if(_oldKilled>=0)then{_this removeMPEventHandler["MPKilled",_oldKilled];};
_this setVariable["DCW_medicalKilledEH",_this addMPEventHandler["MPKilled",{_this call DCW_fnc_handleKilled;}]];
