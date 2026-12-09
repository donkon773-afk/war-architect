from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
M = ROOT / 'missions/Australia2038.australia'
J = Path('C:/Users/Admin/Desktop/ИИ/JevLuna_Commander')
def edit(path, old, new):
    s = path.read_text(encoding='utf-8-sig')
    assert old in s, (path, old[:100])
    path.write_text(s.replace(old, new, 1), encoding='utf-8')

# Share recipient/position binding across radio paths. Retain the snapshot while the LLM works.
p=M/'functions/sofRadio/fn_sofRadioAction.sqf'
edit(p, 'private _intent = [_text] call A38_fnc_sofRadioParse;', '''private _roster = (units group _unit) select {alive _x && {!isPlayer _x}};
([_unit, _text, _roster, _aim] call A38_fnc_sofRadioResolve) params ["_members", "_boundAim", "_problem"];
if (_problem != "") exitWith { [_problem] call _reply; };
_aim = _boundAim;
private _intent = [_text] call A38_fnc_sofRadioParse;
private _serial = (_unit getVariable ["A38_orderSerial", 0]) + 1;
_unit setVariable ["A38_orderSerial", _serial];''')
edit(p, '[_unit, _intent, _aim, _focus] spawn A38_fnc_sofRadioDispatch;', '[_unit, _intent, _aim, _focus, _members] call A38_fnc_sofRadioDispatch;')
edit(p, '_intent, _now + 30]]', '_intent, _now + 30, _members, _serial]]')
p=M/'functions/sofRadio/fn_sofRadioTick.sqf'
edit(p, '"_fallback", "_expires"];', '"_fallback", "_expires", ["_members", []], ["_serial", -1]];')
edit(p, '&& {leader _group isEqualTo _unit}) then {', '&& {leader _group isEqualTo _unit} && {(_unit getVariable ["A38_orderSerial", -2]) == _serial}) then {')
edit(p, '[_unit, _intent, _aim, _vehicle] call', '[_unit, _intent, _aim, _vehicle, _members] call')
p=M/'functions/sofRadio/fn_sofRadioDispatch.sqf'
edit(p, 'params ["_unit", "_intent", "_aim", "_vehicle"];', 'params ["_unit", "_intent", "_aim", "_vehicle", ["_selected", []]];')
edit(p, 'private _members = (units group _unit) select {alive _x && {!isPlayer _x}};', '''private _members = _selected select {alive _x && {!isPlayer _x} && {group _x == group _unit}};
if !(_intent in ["HOLD","FOLLOW","MOVE","COVER","STEALTH","CEASE","FIRE","BOARD","EXIT","REPORT"]) exitWith {};''')
edit(p, '[format ["Отряд: принято, %1.", _labels getOrDefault [_intent, "выполняем"]]]', '[format ["%1: %2.", (_members apply {str (groupId _x)}) joinString ", ", _labels getOrDefault [_intent, "выполняем"]]]')
p=M/'functions/sofRadio/fn_sofRadioExecute.sqf'
s=p.read_text(encoding='utf-8')
a=s.index('if (local group _leader')
b=s.index('\n{\n    switch', a)
s=s[:a]+s[b:]
s=s.replace('case "CEASE": { _x disableAI "TARGET"; _x disableAI "AUTOTARGET"; _x doTarget objNull; };', 'case "CEASE": { _x setUnitCombatMode "BLUE"; _x doTarget objNull; };')
s=s.replace('case "FIRE": { _x enableAI "TARGET"; _x enableAI "AUTOTARGET"; _x setUnitPos "AUTO"; };', 'case "FIRE": { _x setUnitCombatMode "YELLOW"; };')
p.write_text(s,encoding='utf-8')
# Negations/questions must not be reinterpreted as commands by substring matching.
p=M/'functions/sofRadio/fn_sofRadioParse.sqf'
edit(p, 'private _words = (toLower _text) splitString " ,.!?:-";', '''private _lower = toLower _text;
if ((_lower find "?") >= 0) exitWith {"NONE"};
private _words = _lower splitString " ,.!?:-";''')
edit(p, 'if (_normal in ["не стрелять", "огонь не открывать", "не открывать огонь"])', 'if ((["не стрелять", "огонь не открывать", "не открывать огонь"] findIf {(_normal find _x) >= 0}) >= 0)')
edit(p, '["не", "нельзя", "кроме", "затем", "потом", "если"]', '["не", "нельзя", "кроме", "затем", "потом", "если", "вижу", "наблюдаю", "противник", "контакт", "почему", "как"]')

# MACS keeps old-mod guards, while an installed mission hook can bind real selected units/grid.
p=J/'addons/JLC_Core/functions/rp/fn_rpRequest.sqf'
edit(p, '// Numeric squad slots and map grids are not bound by this dialogue channel.', '''private _addressBound = false;
private _gridBound = false;
private _resolver = ["rpResolve", ""] call JLC_fnc_setting;
if (_target == "SQUAD" && {_resolver != ""}) then {
    private _resolved = [_player, _text, +_units, +_lookPos] call (missionNamespace getVariable [_resolver, {}]);
    if (!isNil "_resolved" && {_resolved isEqualType []} && {count _resolved == 5}) then {
        _resolved params ["_selected", "_pos", "_issue", "_address", "_grid"];
        _units = _selected select {_x in _units};
        _lookPos = _pos;
        _problem = _issue;
        _addressBound = _address;
        _gridBound = _grid;
        _npc = _units param [0, objNull];
    };
};
if (_problem != "") exitWith {[_problem] call _notify;};
// Older missions still need a clarification instead of a guessed target.''')
edit(p, 'if (_target isEqualTo "SQUAD" && {', 'if (_target isEqualTo "SQUAD" && {!_addressBound} && {')
edit(p, 'if (!_desk && {\n    _lower regexMatch', 'if (!_desk && {!_gridBound} && {\n    _lower regexMatch')
edit(p, '_allowed = _allowed arrayIntersect _allowed;', '''if (_gridBound) then {_allowed = _allowed - ["FOLLOW", "MOVE_HERE"];};
_allowed = _allowed arrayIntersect _allowed;
private _serial = (_player getVariable ["A38_orderSerial", 0]) + 1;
if (_target == "SQUAD") then {_player setVariable ["A38_orderSerial", _serial];};''')
edit(p, '"squad", count _units,', '''"squad", count _units,
    "addressBound", _addressBound,
    "gridBound", _gridBound,
    "recipients", _units apply {format ["%1: %2", groupId _x, name _x]},
    "destination", if (_gridBound) then {mapGridPosition _lookPos} else {""},''')
edit(p, '_uid, _name, _text, _group]] call JLC_fnc_send;', '_uid, _name, _text, _group, _serial, diag_tickTime]] call JLC_fnc_send;')
p=J/'addons/JLC_Core/functions/rp/fn_rpApply.sqf'
edit(p, '["_group", grpNull]];', '["_group", grpNull], ["_serial", -1], ["_sentAt", -1]];')
edit(p, 'if (isNull _player) exitWith {};', '''if (isNull _player || {!alive _player}) exitWith {};
if (_target == "SQUAD" && {_serial >= 0} && {
    (_player getVariable ["A38_orderSerial", -2]) != _serial || {diag_tickTime - _sentAt > 30}
    || {leader group _player != _player}
}) exitWith {};
if (_target == "SQUAD") then {_units = _units select {group _x == group _player && {!isPlayer _x}};};''')
p=J/'addons/JLC_Core/functions/rp/fn_rpExec.sqf'
edit(p, '(_lookPos distance2D _player) < 2000}) then {{_x doMove', '(_lookPos distance2D _player) <= 5000}) then {{_x doMove')
edit(p, '_x setUnitCombatMode "GREEN";', '_x setUnitCombatMode "BLUE"; _x doTarget objNull;')
# Remote GetOut can invoke mod handlers containing sleep; run engine actions in a scheduled context.
edit(p, 'remoteExecCall ["JLC_fnc_rpExec", owner _x]', 'remoteExec ["JLC_fnc_rpExec", owner _x]')
edit(p, 'if (isRemoteExecuted && {remoteExecutedOwner != 2}) exitWith {};', '''if (isRemoteExecuted && {remoteExecutedOwner != 2}) exitWith {};
if (!canSuspend) exitWith {_this spawn JLC_fnc_rpExec;};''')
