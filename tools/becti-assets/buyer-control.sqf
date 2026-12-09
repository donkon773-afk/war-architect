/* Reattach buyer-owned crew groups after player respawn/reconnect. */
if (!isServer) exitWith {};
[] spawn {
    while {!(missionNamespace getVariable ["CTI_GameOver", false])} do {
        sleep 5;
        {
            private _group = _x;
            private _uid = _group getVariable ["WA_BECTI_ownerUID", ""];
            if (_uid != "") then {
                private _buyer = (allPlayers select {
                    alive _x &&
                    {getPlayerUID _x == _uid} &&
                    {side group _x == side _group}
                }) param [0, objNull];
                if (!isNull _buyer) then {
                    [_buyer, _group] call NeroOP_fnc_bectiAttachBuyer;
                };
            };
        } forEach allGroups;
    };
};
