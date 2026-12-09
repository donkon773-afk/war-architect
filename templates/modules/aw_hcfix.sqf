// War Architect · High Command слушается приказов.
// Причина ошибки (найдена в «Южном кресте», acw\shop\fn_order.sqf, и во «Фронте», nf\net.sqf): командир, остановленный doStop,
// игнорирует все следующие точки High Command и Зевса, пока его не отпустят. Правило для своих скриптов: отрядам игроков
// doStop не давать; стоять — точкой MOVE на месте. Этот модуль — страховка для мест, которые остановку всё же делают:
// игрок раз в 3 с смотрит свои отряды High Command; если текущая точка сменилась (пришёл новый приказ), командира
// отпускают там, где он локален (doFollow — локальный аргумент), и заново выдают текущую точку.

// у владельца командира: снять doStop и вернуть отряд на маршрут
AW_fnc_hcRelease = {
    params [["_g", grpNull, [grpNull]]];
    if (isNull _g) exitWith {};
    private _l = leader _g;
    if (isNull _l || {!local _l} || {!alive _l}) exitWith {};
    { if (local _x && {alive _x}) then { _x doFollow _l } } forEach (units _g);
    _l doFollow _l;
    private _cw = currentWaypoint _g;
    if (_cw >= 0 && {_cw < count (waypoints _g)}) then { _g setCurrentWaypoint [_g, _cw] };
};

if (!hasInterface) exitWith {};
if (!isNil "AW_hcLoop") exitWith {};
AW_hcLoop = [] spawn {
    waitUntil { sleep 1; !isNull player };
    while { true } do {
        {
            private _g = _x;
            private _cw = currentWaypoint _g;
            if (_cw >= 0 && {_cw < count (waypoints _g)}) then {
                private _p = waypointPosition [_g, _cw];
                private _sig = format ["%1|%2|%3", _cw, round (_p select 0), round (_p select 1)];
                if (_sig != (_g getVariable ["AW_hcSig", ""])) then {
                    _g setVariable ["AW_hcSig", _sig];
                    private _l = leader _g;
                    // новый приказ, а командир стоит дальше 30 м от цели — отпустить
                    if (!isNull _l && {alive _l} && {!isPlayer _l} && {(_l distance2D _p) > 30}) then {
                        [_g] remoteExecCall ["AW_fnc_hcRelease", _l];
                    };
                };
            };
        } forEach ((hcAllGroups player) select { !isNull _x });
        sleep 3;
    };
};
