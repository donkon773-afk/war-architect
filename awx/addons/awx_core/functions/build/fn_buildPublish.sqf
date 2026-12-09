/*
    AWX_fnc_buildPublish  (server)
    Publishes the client view of AWX_buildSites as AWX_buildPublic.
*/
if (!isServer) exitWith {};
AWX_buildPublic = AWX_buildSites apply { [_x select 0, _x select 1, _x select 2, _x select 3, _x select 4, _x select 5] };
publicVariable "AWX_buildPublic";
