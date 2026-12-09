/* Client. Display a local faction list and dossier before committing a new profile. */
if (!hasInterface || {!alive player} || {(missionNamespace getVariable ["A38_SOF_ORIGIN", ""]) != ""}) exitWith {};
if (dialog) exitWith {};
disableSerialization;
private _parent = findDisplay 46;
if (isNull _parent) exitWith {};
private _d = _parent createDisplay "RscDisplayEmpty";
if (isNull _d) exitWith {};
private _w = 0.66 * safeZoneW;
private _h = 0.60 * safeZoneH;
private _left = safeZoneX + (safeZoneW - _w) / 2;
private _top = safeZoneY + (safeZoneH - _h) / 2;
private _layout = {
    params ["_cls", "_id", "_x", "_y", "_width", "_height"];
    private _ctrl = _d ctrlCreate [_cls, _id];
    _ctrl ctrlSetPosition [_left + _x * _w, _top + _y * _h, _width * _w, _height * _h];
    _ctrl ctrlCommit 0;
    _ctrl
};
private _bg = ["RscText", 38100, 0, 0, 1, 1] call _layout;
_bg ctrlSetBackgroundColor [0.025, 0.042, 0.045, 0.97];
private _title = ["RscText", 38101, 0.035, 0.03, 0.93, 0.12] call _layout;
_title ctrlSetText "НАЗНАЧЕНИЕ В ССО · СЕРЖАНТ";
private _list = ["RscListbox", 38102, 0.04, 0.20, 0.37, 0.56] call _layout;
private _note = ["RscStructuredText", 38103, 0.44, 0.20, 0.51, 0.58] call _layout;
_list ctrlAddEventHandler ["LBSelChanged", {
    params ["_list", "_row"];
    if (_row >= 0) then {
        private _dossier = [_list lbData _row] call A38_fnc_sofOrigin;
        ((ctrlParent _list) displayCtrl 38101) ctrlSetText (["НАЗНАЧЕНИЕ В ССО · СЕРЖАНТ", "НАЗНАЧЕНИЕ В ГУР МО · СЕРЖАНТ"] select ((_list lbData _row) == "UA"));
        ((ctrlParent _list) displayCtrl 38103) ctrlSetStructuredText parseText format ["<t color='#a6d8c3' size='1.05'>%1</t><br/><br/>%2<br/><br/>Девять бойцов поступят под ваше командование.<br/><br/><t color='#e0c060'>%3</t>", _dossier select 1, _dossier select 2,
            ["Свободная игра: штаб выдаёт основные приказы и дополнительные задания.", "Сюжетная линия ГУР МО."] select ((_list lbData _row) == "UA")];
    };
}];
{
    private _dossier = [_x] call A38_fnc_sofOrigin;
    private _i = _list lbAdd (_dossier select 1);
    _list lbSetData [_i, _x];
} forEach ["AUS", "US", "UK", "USMC", "CA", "FR", "DE", "UA"];
_list lbSetCurSel 0;

private _cancel = ["RscButton", 38104, 0.04, 0.83, 0.37, 0.11] call _layout;
_cancel ctrlSetText "ПОЗЖЕ";
_cancel ctrlAddEventHandler ["ButtonClick", { (ctrlParent (_this select 0)) closeDisplay 2; }];
private _choose = ["RscButton", 38105, 0.55, 0.83, 0.40, 0.11] call _layout;
_choose ctrlSetText "ПРИНЯТЬ НАЗНАЧЕНИЕ";
_choose ctrlAddEventHandler ["ButtonClick", {
    private _d = ctrlParent (_this select 0);
    private _list = _d displayCtrl 38102;
    private _i = lbCurSel _list;
    if (_i >= 0 && {alive player}) then {
        [player, _list lbData _i] remoteExecCall ["A38_fnc_sofSelect", 2];
        _d closeDisplay 1;
    };
}];
