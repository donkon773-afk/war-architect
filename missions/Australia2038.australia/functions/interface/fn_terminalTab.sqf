/* A38_fnc_terminalTab — switches the terminal tab; "SERVICES" is the old name of the HQ tab. */
params ["_mode"];
if (_mode == "SERVICES") then { _mode = "HQ"; };
if !(_mode in ["OPS", "BUY", "BUILD", "TRAVEL", "HQ"]) exitWith {};
uiNamespace setVariable ["A38_TERM_MODE", _mode];
uiNamespace setVariable ["A38_TERM_STAGE", 0];
uiNamespace setVariable ["A38_TERM_FACTION", ""];
uiNamespace setVariable ["A38_TERM_ASSET_KIND", ""];
uiNamespace setVariable ["A38_TERM_OP_ID", ""];
uiNamespace setVariable ["A38_TERM_SEARCH", ""];
// The field is the search everywhere and the grid on the HQ tab, which keeps what was typed there.
((findDisplay 38000) displayCtrl 38004) ctrlSetText (["", uiNamespace getVariable ["A38_TERM_GRID", ""]] select (_mode == "HQ"));
[] call A38_fnc_terminalFill;
