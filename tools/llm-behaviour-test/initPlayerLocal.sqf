/* Observer HUD: Luna's strategy per side, Jev's squad decisions by source and the act.
 * Zeus comes from NeroOP_fnc_zeusClient ("Открыть Zeus" action). */
params ["_player"];
[] spawn NeroOP_fnc_zeusClient;

if ((["WALLM_Observer", 1] call BIS_fnc_getParamValue) == 1) then {
    _player allowDamage false;
    _player setCaptive true;
};

_player createDiaryRecord ["Diary", ["Как смотреть тест", "
Zeus: действие «Открыть Zeus» (колесо мыши). Все боты и техника редактируются.<br/><br/>
Карта (M): круги — цели (серый — ничья, синий — США, красный — РФ, зелёный — армия Такистана). Значки отделений подписаны последним решением Jev: действие, источник (JEV / DOCTRINE / JEV+GUARD) и уверенность.<br/><br/>
Подсказка справа обновляется каждые 5 с: стратегия Luna по каждой стороне и счётчик решений отделений. Если через минуту решений нет — мост Jev·Luna не отвечает.<br/><br/>
Журнал поведения: RPT сервера, строки [WALLM] — SPAWN, STRATEGY, TACTIC, STATE (каждые 30 с), CONTACT, DISMOUNT, KILLED, CAPTURE, SUMMARY (каждые 5 мин).
"]];
_player createDiaryRecord ["Diary", ["Сценарий", "
Три армии на Такистане на расстоянии ~5 км: США (юго-запад), РФ (юго-восток), армия Такистана (север).<br/>
У каждой: танки (3 машины с экипажами), БМП с десантом (2 машины, десант высаживается на рубеже до цели или при противнике ближе 600 м), большая смешанная пехота, разведка, штурмовой отряд на БТР (7 штурмовиков в десанте).<br/><br/>
Акт 1 — разведка: огонь только в ответ, стороны ищут противника и строят план.<br/>
Акт 2 — бой: ограничения сняты; ориентиры для ИИ — танки поддерживают пехоту, десант высаживается вне огня под прикрытием пушки БМП, штурмовой отряд на БТР высаживается у цели и штурмует её, разведка наводит.<br/>
Конец — по лимиту времени.
"]];

[] spawn {
    private _started = time;
    while { true } do {
        private _act = missionNamespace getVariable ["WALLM_act", 0];
        private _strategies = missionNamespace getVariable ["WALLM_lastStrategy", createHashMap];
        private _tactics = missionNamespace getVariable ["WALLM_tactics", createHashMap];
        private _directives = missionNamespace getVariable ["WALLM_lastDirective", createHashMap];
        private _lines = [format ["<t size='1.2' color='#ffd166'>Тест ИИ · Такистан · акт %1</t>", _act]];
        {
            _x params ["_key", "_color", "_label"];
            private _s = _strategies getOrDefault [_key, []];
            if (_s isEqualTo []) then {
                _lines pushBack format ["<t color='%1'>%2</t>: стратегии ещё нет", _color, _label];
            } else {
                _s params ["_at", "_posture", "_objective", "_roe", "_source", "_summary"];
                _lines pushBack format ["<t color='%1'>%2</t>: %3 → %4, %5 <t color='#999999'>[%6, %7 с назад]</t>", _color, _label, _posture, _objective, _roe, _source, round (time - _at)];
                if !(_summary isEqualTo "") then { _lines pushBack format ["<t size='0.85' color='#cccccc'>%1</t>", _summary] };
            };
            private _d = _directives getOrDefault [_key, []];
            if !(_d isEqualTo []) then {
                _lines pushBack format ["<t size='0.85' color='#c9a7ff'>Верховное: %1, приоритет %2 [%3, %4 с назад]</t>", _d select 1, (_d select 2) joinString " > ", _d select 3, round (time - (_d select 0))];
            };
        } forEach [["WEST", "#4ea8ff", "США"], ["EAST", "#ff5c5c", "РФ"], ["GUER", "#6bd36b", "Армия Такистана"]];
        private _total = 0;
        private _parts = [];
        { _total = _total + _y; _parts pushBack format ["%1 %2", _x, _y] } forEach _tactics;
        _lines pushBack format ["Решений отделений: %1 (%2)", _total, _parts joinString ", "];
        if (_total == 0 && {(time - _started) > 60}) then { _lines pushBack "<t color='#ff8800'>Мост Jev·Luna не отвечает: проверьте центр Jev·Luna (127.0.0.1:5812)</t>" };
        hintSilent parseText (_lines joinString "<br/>");
        sleep 5;
    };
};
