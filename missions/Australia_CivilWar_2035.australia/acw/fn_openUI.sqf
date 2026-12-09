if (!hasInterface || {!alive player}) exitWith {};
if (!(missionNamespace getVariable ["ACW_ready",false])) exitWith {hint "Штаб разворачивается. Подождите несколько секунд.";};
if (dialog || {!isNull findDisplay 312}) exitWith {};
createDialog "ACW_Command";
