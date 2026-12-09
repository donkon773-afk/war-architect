/*
    A38_fnc_terminal — opens the operations terminal.
    Modes: "OPS" military operations, "HQ" reports, support and HQ resources ("SERVICES" is its old name),
    "BUY" purchase of infantry and vehicles, "COMMAND" tactical group command, "BUILD" field sites, "TRAVEL" transit.
    The point the player looks at is taken before the tablet covers the view and the server keeps it for
    reports and support (A38_fnc_supportLook). It stays a look there, with its age limit and, for aircraft,
    the sector of view; the HQ tab only shows it and sends nothing but a mark on the map as a point.
    Params: 0 STRING mode, 1 BOOL keep the HQ point, grid and row (the return from the map)
*/
#include "..\..\a38_macros.hpp"
params [["_mode", "OPS"], ["_keep", false]];
if (!hasInterface) exitWith {};
if (_mode == "SERVICES") then { _mode = "HQ"; };
private _view = getCameraViewDirection player;
private _azimuth = (((_view select 0) atan2 (_view select 1)) + 360) mod 360;
private _aim = screenToWorld [0.5, 0.5];
_aim = [_aim select 0, _aim select 1, 0];
[player, _aim, _azimuth, getConnectedUAV player] remoteExecCall ["A38_fnc_supportLook", 2];
if (!createDialog "A38_Terminal") exitWith {};
uiNamespace setVariable ["A38_TERM_MODE", _mode];
uiNamespace setVariable ["A38_TERM_STAGE", 0];
uiNamespace setVariable ["A38_TERM_FID", ""];
uiNamespace setVariable ["A38_TERM_OP_ID", ""];
uiNamespace setVariable ["A38_TERM_CARGO", "FOOD"];
uiNamespace setVariable ["A38_TERM_FACTION", ""];
uiNamespace setVariable ["A38_TERM_ASSET_KIND", ""];
uiNamespace setVariable ["A38_TERM_SEARCH", ""];
uiNamespace setVariable ["A38_TERM_FILTER", 0];
uiNamespace setVariable ["A38_TERM_LOOK", [_aim, []] select (surfaceIsWater _aim || {player distance2D _aim > 3000})];
uiNamespace setVariable ["A38_TERM_LOOK_AT", diag_tickTime];
if (!_keep) then {
    A38_SUPPORT_POINT = [];
    uiNamespace setVariable ["A38_TERM_GRID", ""];
    uiNamespace setVariable ["A38_TERM_HQ_ROW", ""];
};
private _filter = (findDisplay 38000) displayCtrl 38006;
{_filter lbAdd _x;} forEach ["Все доступные операции", "Основная сюжетная ветка", "Принятые задания", "Архив операций"];
_filter lbSetCurSel 0;
if (_mode == "HQ") then { ((findDisplay 38000) displayCtrl 38004) ctrlSetText (uiNamespace getVariable ["A38_TERM_GRID", ""]); };
[] call A38_fnc_terminalFill;
