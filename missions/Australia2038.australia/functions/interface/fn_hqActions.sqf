/*
    A38_fnc_hqActions — actions on the operations laptop.
    Saving and reset are only requested here; the server loop performs them,
    so they never race with the simulation.
    Params: 0: OBJECT laptop
*/
#include "..\..\a38_macros.hpp"
if (!hasInterface) exitWith {};
params ["_laptop"];
if (isNull _laptop) exitWith {};

_laptop addAction ["<t color='#e0c060'>Оперативная сводка</t>", { [] call A38_fnc_showReport; }, nil, 9, true, true, "", "true", 4];
_laptop addAction ["<t color='#e0c060'>Военные операции</t>", { ["OPS"] call A38_fnc_terminal; }, nil, 8, true, true, "", "true", 4];
_laptop addAction ["Штаб", { ["SERVICES"] call A38_fnc_terminal; }, nil, 7, false, true, "", "true", 4];
_laptop addAction ["<t color='#7fd17f'>Закупка техники и пехоты</t>", { ["BUY"] call A38_fnc_terminal; }, nil, 7.5, false, true, "", "true", 4];
_laptop addAction ["<t color='#7fd17f'>Арсенал ССО</t>", { ["Open", [true]] spawn BIS_fnc_arsenal; }, nil, 7.2, false, true, "", "side group _this == west", 4];
_laptop addAction ["Командование тактической группой", { ["COMMAND"] call A38_fnc_terminal; }, nil, 6, false, true, "", "([] call A38_fnc_myRank) >= 6", 4];
_laptop addAction ["Сохранить кампанию", {
    A38_SAVE_REQUEST = true;
    publicVariableServer "A38_SAVE_REQUEST";
    hint "Сохранение запрошено.";
}, nil, 5, false, true, "", "true", 4];
_laptop addAction ["<t color='#7fd17f'>Завершить кампанию (итог войны достигнут)</t>", {
    [] remoteExec ["A38_fnc_endCampaign", 2];
}, nil, 4, false, true, "", "((missionNamespace getVariable ['A38_PUBLIC', []]) param [8, '']) != ''", 4];
_laptop addAction ["<t color='#d06060'>Начать новую кампанию…</t>", {
    params ["_target"];
    hint parseText "<t color='#d06060'>Текущая кампания будет заменена новой при следующем запуске сценария.</t><br/>Подтвердите в течение 15 секунд.";
    private _id = _target addAction ["<t color='#d06060'>Подтвердить: новая кампания</t>", {
        params ["_target", "_caller", "_id"];
        _target removeAction _id;
        [] remoteExec ["A38_fnc_resetCampaign", 2];
        hint "Сохранение сброшено (резервная копия оставлена). Перезапустите сценарий.";
    }, nil, 10, false, true, "", "true", 4];
    [_target, _id] spawn { params ["_target", "_id"]; sleep 15; _target removeAction _id; };
}, nil, 1, false, true, "", "isServer || {serverCommandAvailable '#kick'}", 4];
