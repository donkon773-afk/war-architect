/*
    A38_fnc_macsRp — the mission's side of a conversation (MACS JLC_rp event, server).
      SURRENDER     notify the player. Supply comes from completed operations.
      HQ_MARK       headquarters marks the enemy it knows about near him on his map;
      HQ_REPORT     his report goes to the HQ queue (A38_fnc_supportReport);
      HQ_SQUAD, HQ_ARMOR, HQ_ARTY, HQ_MLRS, HQ_CAS, HQ_INTERCEPT
                    his request goes to the HQ queue (A38_fnc_supportRequest). The mission decides and
                    answers on a line of its own; the player's words carry the point;
      CMD_FORWARD   the report goes to the supreme command's next decision (theatre report);
      SQ_GOTO       his soldiers go to the district or the grid in his words: the drivers of their vehicles and
                    of his own, the men on foot on foot;
      GROUP_*       an allied unit got an order by radio: the mission's own orders leave it alone
                    for five minutes, like a Zeus waypoint (A38_fnc_physOrders).
    Params: _this = [player, speaker, units, action, say, mood, source, target, player's words, ally group]
*/
#include "..\..\a38_macros.hpp"
if (!isServer || {isRemoteExecuted}) exitWith {};
params ["_player", "_speaker", "_units", "_action", "_say", "_mood", "_source", ["_target", ""], ["_text", ""], ["_group", grpNull]];
if (isNull _player) exitWith {};
switch (_action) do {
    case "SURRENDER": {
        ["Пленный взят без боя.", false] remoteExec ["A38_fnc_playerMessage", _player];
    };
    case "HQ_MARK": {
        [[_player, 3000] call A38_fnc_knownEnemies] remoteExec ["A38_fnc_radioMarks", _player];
    };
    case "HQ_REPORT": {
        // "Группа на месте", "у нас тихо": nothing about the enemy, nothing to check and nothing to ask.
        ([_text] call A38_fnc_supportParse) params ["_intent", "_kind"];
        if (_intent == "REPORT" || {count (_text regexFind ["[0-9]{3}[ ,:;/-]*[0-9]{3}/g"]) > 0} || {([_text] call A38_fnc_supportBearing) >= 0}) then {
            [_player, _kind, [], _text, "RADIO"] call A38_fnc_supportReport;
        };
    };
    case "SQ_GOTO": {
        ([_player, _text, [], "RADIO"] call A38_fnc_supportPoint) params ["_pos", "_source"];
        if (_source in ["GRID", "SECTOR"]) then {
            private _rides = (([vehicle _player] + (_units apply { vehicle _x })) select { !(_x isKindOf "CAManBase") });
            _rides = _rides arrayIntersect _rides;
            private _men = (_rides apply { driver _x }) select { alive _x && {!isPlayer _x} };
            _men append (_units select { (vehicle _x) isEqualTo _x });
            if (count _men > 0) then { [_player, "MOVE", _pos, objNull, _men] remoteExec ["A38_fnc_sofRadioExecute", _player]; };
        } else {
            ["Название района или координаты не разобраны, бойцы остались на месте.", false] remoteExec ["A38_fnc_playerMessage", _player];
        };
    };
    case "HQ_SQUAD";
    case "HQ_ARMOR";
    case "HQ_ARTY";
    case "HQ_MLRS";
    case "HQ_CAS";
    case "HQ_INTERCEPT": {
        [_player, _action select [3], [], _text, "RADIO"] call A38_fnc_supportRequest;
    };
    case "CMD_FORWARD": {
        // Letters, not bytes: toArray counts characters and keeps a Cyrillic word whole.
        private _report = toString ((toArray _text) select [0, 160]);
        A38_MACS_REQUESTS pushBack [round (A38_NOW / 60), name _player, _report];
        if (count A38_MACS_REQUESTS > 2) then { A38_MACS_REQUESTS deleteAt 0; };
        ["MACS", ["radio: report to the supreme command from %1: %2", name _player, _report]] call A38_fnc_log;
    };
};
if (_action in ["GROUP_COME", "GROUP_MOVE_LOOK", "GROUP_HOLD", "GROUP_ATTACK_LOOK", "GROUP_DEFEND_LOOK"] && {!isNull _group}) then {
    _group setVariable ["A38_zeusUntil", time + 300];
};
if (_action != "NONE") then { ["MACS", ["rp (%1): %2 -> %3 (%4, %5 units)", _target, [name _speaker, _target] select (isNull _speaker), _action, _source, count _units]] call A38_fnc_log; };
