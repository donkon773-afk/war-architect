// War Architect · дальность прорисовки (клиент). Из «Южного креста» (acw\fn_viewDistance.sqf) и «Фронта» (nf\perf.sqf).
// air:    свой самолёт/вертолёт выше 15 м или быстрее 90 км/ч, или камера подключённого летящего дрона;
//         режим держится airHold с после посадки — на висении у земли мир не перерисовывается каждые несколько секунд.
// zeus:   открыт интерфейс Зевса (окно 312).
// ground: всё остальное.
// Выключить на ходу: AW_viewAuto = false (возвращаются собственные настройки игрока).
if (!hasInterface) exitWith {};
if (!isNil "AW_viewLoop") exitWith {};
AW_viewAuto = true;
AW_viewLoop = [] spawn {
    waitUntil { sleep 1; !isNull player };
    private _own = [viewDistance, getObjectViewDistance select 0];
    private _mode = "";
    private _airUntil = -1;
    private _flying = { params ["_v"]; !isNull _v && {_v isKindOf "Air"} && {((getPosATL _v) select 2) > 15 || {speed _v > 90}} };
    while { true } do {
        if (AW_viewAuto) then {
            private _seat = vehicle player;
            private _eye = cameraOn;
            if ([_seat] call _flying || {!isNull _eye && {_eye != _seat} && {[_eye] call _flying}}) then { _airUntil = time + (AW_cfg get "airHold") };
            private _now = if (time < _airUntil) then { "air" } else { ["ground", "zeus"] select (!isNull (findDisplay 312)) };
            if (_now != _mode) then {
                _mode = _now;
                private _want = switch (_mode) do {
                    case "air":  { [AW_cfg get "viewAir",  AW_cfg get "objAir"] };
                    case "zeus": { [AW_cfg get "viewZeus", AW_cfg get "objZeus"] };
                    default      { [AW_cfg get "viewGround", AW_cfg get "objGround"] };
                };
                setViewDistance (_want select 0);
                setObjectViewDistance (_want select 1);
                ["VIEW", format ["%1: обзор %2 м, объекты %3 м", _mode, _want select 0, _want select 1]] call AW_fnc_log;
            };
        } else {
            if (_mode != "") then { _mode = ""; setViewDistance (_own select 0); setObjectViewDistance (_own select 1) };
        };
        sleep ([4, 1.5] select (_mode in ["air", "zeus"]));
    };
};
