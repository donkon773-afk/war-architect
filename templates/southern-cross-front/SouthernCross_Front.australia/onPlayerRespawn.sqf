// Сетевая игра: после возрождения сервер переносит бойца к живому товарищу по отряду или к ближайшей КШМ / базе коалиции.
// В режиме ЧВК боец получает снаряжение своей роли в группе Хансман; в режиме отряда — штатное снаряжение класса.
params ["_new", "_old"];
if (!isMultiplayer || {isNull _new} || {isNull _old}) exitWith {};
private _from = getPosATL _old;
[_new, _from] spawn {
    params ["_new", "_from"];
    sleep 0.4;
    if (!isNull _new && {alive _new}) then {
        [_new, _from] remoteExec ["NF_fnc_respawnPlace", 2];
        // ЧВК: тот же человек группы Хансман (имя, облик, снаряжение роли) — sx\pmc.sqf
        [_new] remoteExec ["SX_fnc_pmcRespawned", 2];
    };
};
