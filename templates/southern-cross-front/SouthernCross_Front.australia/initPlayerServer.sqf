// «Южный крест · Фронт» — подключение игрока на сервере.
// Война идёт сразу: игрок остаётся в полном снаряжении своего класса, прикрепляется к группе коалиции
// и при подключении в ход боя переносится к живому отряду или к базе WEST (либо восстанавливает сохранение).
params ["_pl", "_jip"];
if (isNull _pl || {_pl isKindOf "HeadlessClient_F"}) exitWith {};

[_pl, _jip] spawn {
    params ["_pl", "_jip"];
    waitUntil { sleep 0.3; isNull _pl || {!isNil "NF_fnc_respawnPlace"} };
    if (isNull _pl) exitWith {};

    // Игровые места в mission.sqm — на западе; при другом стартовом выборе переводим бойца на сторону лагеря игроков
    if (side group _pl != SX_sideW) then {
        private _pg = missionNamespace getVariable ["NF_playerGroup", grpNull];
        if (!isNull _pg && {side _pg == SX_sideW}) then {
            [_pl] joinSilent _pg;
        } else {
            private _ng = createGroup [SX_sideW, true];
            [_pl] joinSilent _ng;
        };
    };
    // Регистрируем или присоединяем игрока к основной группе коалиции
    if (side group _pl == SX_sideW) then {
        private _pg = missionNamespace getVariable ["NF_playerGroup", grpNull];
        if (isNull _pg || {({ alive _x } count (units _pg)) == 0}) then {
            NF_playerGroup = group _pl;
            publicVariable "NF_playerGroup";
        } else {
            if (group _pl != _pg) then {
                [_pl, "joinSilent", _pg] call NF_fnc_netCall;
            };
        };
    };

    // Если есть запись в сохранении миссии — восстанавливаем состояние бойца
    private _restored = false;
    if (!isNil "NF_saveMembers" && {!isNil "NF_fnc_rpPlayerKey"} && {!isNil "NF_fnc_saveApplyPlayer"}) then {
        private _key = _pl call NF_fnc_rpPlayerKey;
        if ((NF_saveMembers findIf { (_x select 1) == _key }) >= 0) then {
            [_pl] call NF_fnc_saveApplyPlayer;
            _restored = true;
        };
    };

    // Если сохранения нет: проверяем, не стоит ли боец в воде или вдали от отряда при JIP
    if (!_restored) then {
        private _pos = getPosATL _pl;
        private _base = "WEST" call NF_fnc_basePos;
        private _needMove = _jip || {surfaceIsWater [_pos select 0, _pos select 1]} || {(side group _pl == SX_sideW) && {(_pos distance2D _base) > 2500}};
        if (_needMove && {side group _pl == SX_sideW}) then {
            [_pl, _pos] call NF_fnc_respawnPlace;
        };
    };
};
