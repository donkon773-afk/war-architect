/* Call or spawn locally. The key and the action share exactly the same path. */
if (!hasInterface || {!isServer} || {isNull player}) exitWith {false};
if (!isNull findDisplay 312) exitWith {true};
if (uiNamespace getVariable ["ACW_zeusOpening", false]) exitWith {true};
if (isNull getAssignedCuratorLogic player) exitWith {
    hint "Zeus подготавливается. Повторите через две секунды.";
    false
};
uiNamespace setVariable ["ACW_zeusOpening", true];
[] spawn {
    [] call ACW_fnc_zeusInventoryCache;
    if (isServer) then {[] call ACW_fnc_zeusSync;};
    closeDialog 0;
    if (visibleMap) then {openMap false;};
    openCuratorInterface;
    uiSleep 0.3;
    uiNamespace setVariable ["ACW_zeusOpening", false];
};
true
