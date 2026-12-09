#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};

private _public = (A38_RADIO_RELAYS select {alive (_x select 3)}) apply {
    _x params ["_id", "_freq", "_range", "_mast", "_index"];
    private _sector = A38_SECTORS select _index;
    [_id, _freq, _range, getPosATL _mast, _sector select S_OWNER, _sector select S_NAME]
};
if !(_public isEqualTo A38_RADIO_PUBLIC) then {
    A38_RADIO_PUBLIC = _public;
    publicVariable "A38_RADIO_PUBLIC";
};

private _now = diag_tickTime;
A38_RADIO_CAPTURES = A38_RADIO_CAPTURES select { _now - (_x select 2) < 600 };
if (!A38_RADIO_LLM || {count A38_RADIO_PENDING == 0}) exitWith {};
A38_RADIO_DB params ["_out", "_in"];
{
    private _uid = _x;
    (A38_RADIO_PENDING get _uid) params ["_id", "_unit", "_group", "_aim", "_vehicle", "_fallback", "_expires", ["_members", []], ["_serial", -1]];
    private _entry = ["read", ["A38_radio_in", _id, []]] call _in;
    private _valid = _entry isEqualType [] && {count _entry == 2} && {(_entry select 0) isEqualTo "response"}
        && {(_entry select 1) isEqualType []} && {count (_entry select 1) == 4};
    if (_valid || {_now >= _expires} || {isNull _unit} || {!isPlayer _unit}) then {
        A38_RADIO_PENDING deleteAt _uid;
        ["deleteKey", ["A38_radio_out", _id]] call _out;
        ["deleteKey", ["A38_radio_in", _id]] call _in;
        if (!isNull _unit && {alive _unit} && {isPlayer _unit} && {group _unit isEqualTo _group} && {leader _group isEqualTo _unit} && {(_unit getVariable ["A38_orderSerial", -2]) == _serial}) then {
            private _intent = _fallback;
            if (_valid && {_now < _expires}) then {
                (_entry select 1) params ["_version", "_rid", "_answer", "_line"];
                if (_version isEqualTo 2 && {_id isEqualTo _rid} && {_answer isEqualType ""} && {_answer in ["HOLD","FOLLOW","MOVE","COVER","STEALTH","CEASE","FIRE","BOARD","EXIT","REPORT"]}) then {
                    _intent = _answer;
                };
            };
            if (_intent == "NONE") then {
                ["Рация: приказ не распознан. Например, «держите позицию» или «выдвигайтесь туда»."] remoteExecCall ["A38_fnc_playerMessage", _unit];
            } else {
                [_unit, _intent, _aim, _vehicle, _members] call A38_fnc_sofRadioDispatch;
            };
        };
    };
} forEach (keys A38_RADIO_PENDING);
