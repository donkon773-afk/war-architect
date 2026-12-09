/* Client. One context action per soldier, no persistent HUD or per-frame work. */
params ["_unit"];
if (!hasInterface || {isNull _unit} || {!local _unit} || {(_unit getVariable ["A38_sofClientBound", objNull]) isEqualTo _unit}) exitWith {};
_unit setVariable ["A38_sofClientBound", _unit];
_unit addAction ["Выбрать подразделение ССО", { [] call A38_fnc_sofChoose; }, nil, 1.5, false, true, "",
    "_this isEqualTo _target && {alive _this} && {(missionNamespace getVariable ['A38_SOF_ORIGIN','']) isEqualTo ''}"];
_unit addAction ["Выполнить действие задачи ССО", {
    private _obj = cursorObject;
    if (!isNull _obj) then { [player, _obj] remoteExecCall ["A38_fnc_sofInteract", 2]; };
}, nil, 2, false, true, "",
    "_this isEqualTo _target && {alive _this} && {!isNull cursorObject} && {_this distance cursorObject < 7} && {(cursorObject getVariable ['A38_sofOp','']) != ''}"];
