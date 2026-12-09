if (!isServer) exitWith {};
params ["_unit", "_intent", "_aim", "_vehicle", ["_selected", []]];
// fn_sofRadioAction calls this inside the player's remote execution; nobody may order another player's group.
if (isMultiplayer && {isRemoteExecuted} && {remoteExecutedOwner != owner _unit}) exitWith {};
if (!alive _unit || {!isPlayer _unit} || {leader group _unit != _unit}) exitWith {};
private _members = _selected select {alive _x && {!isPlayer _x} && {group _x == group _unit} && {!(_x getVariable ["A38_sofEvac", false])}};
if (count _this < 5) then {_members = (units group _unit) select {alive _x && {!isPlayer _x} && {!(_x getVariable ["A38_sofEvac", false])}};};
if !(_intent in ["HOLD","FOLLOW","MOVE","COVER","STEALTH","CEASE","FIRE","BOARD","EXIT","REPORT"]) exitWith {};
if (_members isEqualTo []) exitWith {
    ["Рация: в отряде нет бойцов, которым можно отдать приказ."] remoteExecCall ["A38_fnc_playerMessage", _unit];
};
if (_intent == "BOARD" && {isNull _vehicle || {!alive _vehicle} || {_vehicle distance _unit > 45} || {locked _vehicle > 1}
    || {(_vehicle emptyPositions "Cargo") <= 0} || {((crew _vehicle) findIf {side group _x != west}) >= 0}}) exitWith {
    ["Отряд: укажите на пустое место в доступной дружественной машине рядом."] remoteExecCall ["A38_fnc_playerMessage", _unit];
};
if (_intent == "REPORT") exitWith {
    private _hurt = {damage _x > 0.25} count _members;
    private _mounted = {vehicle _x != _x} count _members;
    [format ["Отряд: %1 в строю, раненых %2, в машинах %3.", count _members, _hurt, _mounted]] remoteExecCall ["A38_fnc_playerMessage", _unit];
};
private _byOwner = createHashMap;
{
    private _own = (owner _x) max 2;
    private _bucket = _byOwner getOrDefault [_own, []];
    _bucket pushBack _x;
    _byOwner set [_own, _bucket];
} forEach _members;
{
    [_unit, _intent, _aim, _vehicle, _byOwner get _x] remoteExecCall ["A38_fnc_sofRadioExecute", _x];
} forEach (keys _byOwner);
private _labels = createHashMapFromArray [
    ["HOLD","держим позицию"], ["FOLLOW","возвращаемся в строй"], ["MOVE","идём к указанной точке"],
    ["COVER","прикрываем направление"], ["STEALTH","идём скрытно"], ["CEASE","огонь прекращён"],
    ["FIRE","огонь разрешён"], ["BOARD","садимся в машину"], ["EXIT","спешиваемся"]
];
[format ["%1: %2.", (_members apply {str (groupId _x)}) joinString ", ", _labels getOrDefault [_intent, "выполняем"]]] remoteExecCall ["A38_fnc_playerMessage", _unit];
