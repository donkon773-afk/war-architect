/* Scheduled action interaction: [target,caller,key] spawn ACW_fnc_interact. */
params ["_target","_caller","_key"];
if (!isServer || {isNull _target} || {!alive _caller} || {vehicle _caller != _caller}) exitWith {false};
private _active = missionNamespace getVariable ["ACW_active",createHashMap];
private _id = _active getOrDefault ["id",""];
if (_id == "" || {(_target getVariable ["ACW_contractId",""]) != _id} || {_caller distance _target > 4}) exitWith {false};
if (_target getVariable ["ACW_interacting",false]) exitWith {hint "Действие уже выполняется.";false};
if (_key == "rescue") exitWith {
 if (!alive _target || {_target getVariable ["ACW_released",false]}) exitWith {false};
 _target setVariable ["ACW_released",true];_target enableAI "PATH";_target setUnitPos "AUTO";
 [_target] joinSilent group _caller;_target doFollow _caller;removeAllActions _target;
 hint "Человек присоединён к отряду. Прикажите ему сесть в транспорт; у места назначения высадите его.";
 true
};
if !(_key in ["eod","recon"]) exitWith {false};
_target setVariable ["ACW_interacting",true];
private _duration = if (_key == "eod") then {8} else {20};
private _deadline = time + _duration;
private _valid = true;
while {time < _deadline && _valid} do {
 _valid = alive _caller && {vehicle _caller == _caller} && {!isNull _target} && {_caller distance _target <= 3} && {((missionNamespace getVariable ["ACW_active",createHashMap]) getOrDefault ["id",""]) == _id};
 if (_key == "eod") then {_valid = _valid && {mineActive _target};} else {_valid = _valid && {alive _target};};
 if (_valid) then {hintSilent format ["%1: %2 сек. Оставайтесь рядом.",if (_key == "eod") then {"Обезвреживание"} else {"Копирование"},ceil(_deadline-time)];sleep 0.25;};
};
_target setVariable ["ACW_interacting",false];
if (!_valid) exitWith {hint "Действие прервано. Подойдите к цели и повторите.";false};
_active = missionNamespace getVariable ["ACW_active",createHashMap];
if ((_active getOrDefault ["id",""]) != _id) exitWith {false};
if (_key == "eod") then {
 private _index = _target getVariable ["ACW_mineIndex",-1];
 private _disarmed = _active getOrDefault ["disarmed",[]];_disarmed pushBackUnique _index;_active set ["disarmed",_disarmed];
 deleteMarker format ["%1_mine_%2",_id,_index];
 // Record success before deleting the mine, so tick cannot mistake it for detonation.
 deleteVehicle _target;
 hint format ["СВУ обезврежено: %1/3",count _disarmed];
} else {
 _active set ["reconDone",true];removeAllActions _target;hint "Разведданные скопированы.";
};
true
