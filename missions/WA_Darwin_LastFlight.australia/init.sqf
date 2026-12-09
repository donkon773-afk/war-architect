call LF_fnc_config;
enableSaving [true,true];
enableTeamSwitch true;
addMissionEventHandler ["Loaded", {
 if (isServer) then {LF_resetTransport = true;};
 if (hasInterface) then {"LF_HUD" cutRsc ["LF_HUD","PLAIN"];};
}];
