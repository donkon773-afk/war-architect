/*
    A38_fnc_diag — periodic health line in the RPT and A38_DIAG for the operations report.
*/
#include "..\..\a38_macros.hpp"

private _virtual = { (_x select F_ALIVE) && {!(_x select F_PHYS)} } count A38_FORMATIONS;
A38_DIAG = [round diag_fps, count allUnits, count allGroups, count A38_PHYS, _virtual, count diag_activeSQFScripts, round A38_NOW];
publicVariable "A38_DIAG";
["DIAG", ["fps=%1 units=%2 groups=%3 physical=%4 virtual=%5 scripts=%6 simTime=%7", A38_DIAG select 0, A38_DIAG select 1, A38_DIAG select 2, A38_DIAG select 3, A38_DIAG select 4, A38_DIAG select 5, A38_DIAG select 6]] call A38_fnc_log;
