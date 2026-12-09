[] spawn {
 waitUntil {sleep 0.1; !isNull player && {!isNil "LF_points"}};
 [] call LF_fnc_playerSetup;
 [] spawn LF_fnc_client;
};
