// War Architect · стартовая пауза на время подбора снаряжения. Обобщение sx\hold.sqf «Южного креста · Фронт».
// В сетевой игре настоящей паузы нет, поэтому: время ×holdClock, ИИ вне групп игроков ближе holdRadius, вся авиация
// и корабли заморожены (enableSimulationGlobal false; размораживаются только замороженные паузой — метка AW_holdFrozen).
// Ведущий (первый игрок, AW_holdHost) получает действие «Начать бой»; Арсенал BIS открывается действием «Арсенал».
// Конец паузы: кнопка ведущего, ведущий вышел на 30 с, или holdMax с. Другие модули ждут: waitUntil { !AW_hold }.
// AW_cfg "holdMax" = 0 — пауза выключена.

AW_fnc_holdRelease = {
    if (!isServer) exitWith {};
    if (isRemoteExecuted && {!isNull (missionNamespace getVariable ["AW_holdHost", objNull])} && {remoteExecutedOwner != owner AW_holdHost}) exitWith {};
    AW_holdStop = true;
};

if (isServer && {isNil "AW_holdLoop"}) then {
    AW_hold = (AW_cfg get "holdMax") > 0;
    publicVariable "AW_hold";
    AW_holdStop = false;
    AW_holdLoop = [] spawn {
        if (!AW_hold) exitWith {};
        private _frozen = [];
        private _clock = timeMultiplier;
        private _t0 = time;
        private _gone = -1;
        waitUntil { sleep 0.5; (allPlayers - entities "HeadlessClient_F") isNotEqualTo [] || {time - _t0 > 60} };
        AW_holdHost = ((allPlayers - entities "HeadlessClient_F") param [0, objNull]);
        publicVariable "AW_holdHost";
        ["HOLD", format ["пауза: ведущий %1", name AW_holdHost]] call AW_fnc_log;
        while { !AW_holdStop } do {
            setTimeMultiplier (AW_cfg get "holdClock");
            private _players = allPlayers - entities "HeadlessClient_F";
            private _pgroups = _players apply { group _x };
            {
                private _o = _x;
                if (simulationEnabled _o && {!(_o getVariable ["AW_holdFrozen", false])} && {!(group effectiveCommander _o in _pgroups)}) then {
                    private _near = _players findIf { _x distance2D _o < (AW_cfg get "holdRadius") } >= 0;
                    if (_o isKindOf "Air" || {_o isKindOf "Ship"} || {_near && {_o isKindOf "CAManBase" || {_o isKindOf "LandVehicle"}}}) then {
                        if ((crew _o) findIf { isPlayer _x } < 0 && {!isPlayer _o}) then {
                            _o enableSimulationGlobal false; _o setVariable ["AW_holdFrozen", true]; _frozen pushBack _o;
                        };
                    };
                };
            } forEach ((allUnits select { isNull objectParent _x }) + vehicles);
            if (isNull AW_holdHost || {!(AW_holdHost in _players)}) then { if (_gone < 0) then { _gone = time } } else { _gone = -1 };
            if ((_gone >= 0 && {time - _gone > 30}) || {time - _t0 > (AW_cfg get "holdMax")}) then { AW_holdStop = true };
            sleep 3;
        };
        { if (!isNull _x) then { _x enableSimulationGlobal true; _x setVariable ["AW_holdFrozen", nil] } } forEach _frozen;
        setTimeMultiplier (_clock max 1);
        AW_hold = false;
        publicVariable "AW_hold";
        ["HOLD", format ["пауза снята, разморожено %1", count _frozen]] call AW_fnc_log;
        "Пауза снята — в бой." remoteExecCall ["systemChat", 0];
    };
};

if (hasInterface) then {
    [] spawn {
        waitUntil { sleep 0.5; !isNull player && {!isNil "AW_hold"} };
        if (!AW_hold) exitWith {};
        waitUntil { sleep 0.5; !isNil "AW_holdHost" || {!AW_hold} };
        if (!AW_hold || {player != AW_holdHost}) exitWith {};
        private _a1 = player addAction ["<t color='#9fd7ff'>Арсенал (пауза)</t>", { ["Open", [true]] spawn BIS_fnc_arsenal }, [], 6, false, true, "", "AW_hold"];
        private _a2 = player addAction ["<t color='#ffd24a'>Начать бой</t>", { [] remoteExecCall ["AW_fnc_holdRelease", 2] }, [], 5, false, true, "", "AW_hold"];
        player allowDamage false;
        hint parseText "<t size='1.1' color='#9fd7ff'>Игра на паузе</t><br/>Мир стоит, пока вы подбираете снаряжение. Пауза снимается действием «Начать бой».";
        waitUntil { sleep 0.5; !AW_hold };
        player removeAction _a1; player removeAction _a2;
        player allowDamage true;
    };
};
