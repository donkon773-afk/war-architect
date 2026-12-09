/* Shared rules. No engine state so calibration can be tested without spawning anything. */
params ["_rule", "_value", ["_other", 0]];
switch (_rule) do {
    case "STANCE": {
        if (_value <= -30) exitWith { "Поддерживают ОРА" };
        if (_value >= 30) exitWith { "Помогают НАТО" };
        "Сохраняют нейтралитет"
    };
    case "TRUST": { (_value + _other) max -100 min 100 };
    case "ALERT": { (_value + _other) max 0 min 100 };
    case "ERROR_RADIUS": {
        // Worst-case error in metres for a fresh report. Moving after the report remains effective.
        private _confidence = _value max 0 min 100;
        (1000 - 9.4 * _confidence) + (180 min ((_other max 0) * 2))
    };
    default { 0 };
}
