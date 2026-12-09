/*
    AWX_fnc_buildPick  (client, scheduled)
    Generic choice dialog built from vanilla controls (RscDisplayEmpty, RscText,
    RscListBox, RscButtonMenuOK/Cancel), so no dialog classes are needed in the mission.
    Disabled entries are shown grey; the caller decides what to do with them.

    Arguments: 0 <STRING> title, 1 <ARRAY> of [text, enabled <BOOL>, tooltip <STRING>]
    Return: <NUMBER> chosen index, -1 when cancelled
*/
params [["_title", "", [""]], ["_items", [], [[]]]];
if (!hasInterface || {_items isEqualTo []}) exitWith { -1 };
private _display = (findDisplay 46) createDisplay "RscDisplayEmpty";
if (isNull _display) exitWith { -1 };
AWX_pickResult = -2;
private _x0 = safeZoneX + safeZoneW * 0.27;
private _y0 = safeZoneY + safeZoneH * 0.18;
private _w = safeZoneW * 0.46;
private _h = safeZoneH * 0.64;
private _bg = _display ctrlCreate ["RscText", -1];
_bg ctrlSetPosition [_x0, _y0, _w, _h];
_bg ctrlSetBackgroundColor [0.05, 0.07, 0.05, 0.94];
_bg ctrlCommit 0;
private _head = _display ctrlCreate ["RscText", -1];
_head ctrlSetPosition [_x0, _y0, _w, 0.05];
_head ctrlSetBackgroundColor [0.36, 0.45, 0.22, 1];
_head ctrlSetText _title;
_head ctrlCommit 0;
private _list = _display ctrlCreate ["RscListBox", -1];
_list ctrlSetPosition [_x0 + 0.01, _y0 + 0.06, _w - 0.02, _h - 0.15];
_list ctrlCommit 0;
{
    _x params [["_text", "", [""]], ["_enabled", true, [true]], ["_tip", "", [""]]];
    private _row = _list lbAdd _text;
    _list lbSetValue [_row, _forEachIndex];
    if (!_enabled) then { _list lbSetColor [_row, [0.55, 0.55, 0.55, 1]] };
    if (_tip != "") then { _list lbSetTooltip [_row, _tip] };
} forEach _items;
_list lbSetCurSel 0;
uiNamespace setVariable ["AWX_pickList", _list];
private _choose = {
    private _l = uiNamespace getVariable ["AWX_pickList", controlNull];
    AWX_pickResult = if (isNull _l || {lbCurSel _l < 0}) then { -1 } else { _l lbValue (lbCurSel _l) };
    (ctrlParent _l) closeDisplay 1;
};
private _ok = _display ctrlCreate ["RscButtonMenuOK", -1];
_ok ctrlSetPosition [_x0 + _w - 0.32, _y0 + _h - 0.07, 0.15, 0.05];
_ok ctrlCommit 0;
_ok ctrlAddEventHandler ["ButtonClick", _choose];
_list ctrlAddEventHandler ["LBDblClick", _choose];
private _cancel = _display ctrlCreate ["RscButtonMenuCancel", -1];
_cancel ctrlSetPosition [_x0 + _w - 0.16, _y0 + _h - 0.07, 0.15, 0.05];
_cancel ctrlCommit 0;
_cancel ctrlAddEventHandler ["ButtonClick", { AWX_pickResult = -1; (ctrlParent (_this select 0)) closeDisplay 2 }];
_display displayAddEventHandler ["Unload", { if (AWX_pickResult == -2) then { AWX_pickResult = -1 } }];
waitUntil { sleep 0.05; AWX_pickResult != -2 };
private _result = AWX_pickResult;
AWX_pickResult = nil;
_result
