/* Validate every field before any mutation. Called by the real dialog Apply button. */
disableSerialization;
private _display = findDisplay 8950;
if (isNull _display || {!hasInterface} || {!isServer}) exitWith {false};
private _entity = _display getVariable ["ACW_entity",objNull];
private _curator = getAssignedCuratorLogic player;
if (isNull _entity || {isNull _curator} || {isPlayer _entity} || {!local _entity} || {!(_entity in curatorEditableObjects _curator)}) exitWith {
    (_display displayCtrl 8959) ctrlSetText "Предмет больше недоступен для редактирования.";
    false
};
private _values = [];
private _invalid = false;
for "_index" from 8951 to 8955 do {
    private _chars = toArray ctrlText (_display displayCtrl _index);
    // Accept decimal dot or comma and an optional leading sign, never arbitrary SQF.
    _chars = _chars apply {if (_x == 44) then {46} else {_x}};
    if (count _chars == 0 || {count _chars > 24} || {{_x in [48,49,50,51,52,53,54,55,56,57]} count _chars == 0}
        || {{_x == 46} count _chars > 1} || {(_chars findIf {!(_x in [43,45,46,48,49,50,51,52,53,54,55,56,57])}) >= 0}
        || {((_chars select [1]) findIf {_x in [43,45]}) >= 0}) then {_invalid = true;};
    private _number = parseNumber toString _chars;
    if (!finite _number) then {_invalid = true;};
    _values pushBack _number;
};
if (_invalid) exitWith {(_display displayCtrl 8959) ctrlSetText "Введите обычные числа во всех пяти полях.";false};
_values params ["_px","_py","_height","_direction","_damage"];
if (_px < 0 || {_px > worldSize} || {_py < 0} || {_py > worldSize} || {_height < -500} || {_height > 20000}
    || {_direction < 0} || {_direction > 360} || {_damage < 0} || {_damage > 1}) exitWith {
    (_display displayCtrl 8959) ctrlSetText format ["X/Y: 0–%1; высота: −500–20000; направление: 0–360; повреждение: 0–1.",worldSize];
    false
};
private _simulation = _display getVariable ["ACW_simulation",true];
private _invulnerable = _display getVariable ["ACW_invulnerable",false];
_entity enableSimulationGlobal false;
_entity setDir _direction;
_entity setPosATL [_px,_py,_height];
_entity allowDamage true;
_entity setDamage _damage;
_entity allowDamage (!_invulnerable);
_entity enableSimulationGlobal _simulation;
_entity setVariable ["ACW_persistZeus",true];
if (!isNil "ACW_persistenceTouched") then {ACW_persistenceTouched pushBackUnique _entity;};
diag_log format ["[ACW][ZEUS] Prop edit entity=%1 pos=%2 direction=%3 damage=%4 simulation=%5 invulnerable=%6",_entity,[_px,_py,_height],_direction,_damage,_simulation,_invulnerable];
// createDialog must be dismissed through the dialog stack before closing the parent curator UI.
closeDialog 1;
true
