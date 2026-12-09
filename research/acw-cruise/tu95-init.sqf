_plane = _this select 0;

// internal cabin light
_lightCabin = "#lightpoint" createVehicleLocal [0,0,0];
_lightCabin setLightBrightness 0.135; // 0.005;
_lightCabin setLightAmbient [0.1,0.1,0.1];
_lightCabin setLightColor [0.1,0.1,0.8];
_lightCabin lightAttachObject [_plane, [0,17.5,-0.5]];

if((speed _plane) < 50) then {
	// force AI to weapon so doors are closed (due to AI constantly selecting bomb weapon)
	_plane selectWeaponTurret ["Laserdesignator_mounted",[0]];
};

_ELS = _plane getVariable "ELS_Active";
if (isNil "_ELS") then {
	_plane setVariable ['ELS_Active', 0, true];
};

missionNamespace setVariable ['NUKESPAWN', false, true];
