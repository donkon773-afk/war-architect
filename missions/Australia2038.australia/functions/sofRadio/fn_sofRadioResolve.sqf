/* Server-owned addressing for both the field radio and MACS. No LLM coordinates or unit IDs.
   Returns [members, position, error, explicitAddress, explicitGrid]. */
params ["_player", "_text", "_members", "_aim"];
// People the group evacuates walk in it but take no orders: MACS hands over every unit of the group.
_members = _members select {!(_x getVariable ["A38_sofEvac", false])};
if (_members isEqualTo []) exitWith {[[], _aim, "В отделении нет бойцов: гражданские приказов не выполняют.", false, false]};
forceUnicode 1;
private _lower = toLower _text;
private _error = "";
private _addressed = false;
private _gridBound = false;
private _chosen = +_members;
private _head = _lower regexFind ["^(?:(?:бойцы|номера|номер|№|#) *)?([0-9]{1,2}(?: *[,и] *[0-9]{1,2})*)(?=[ ,:;.!–—-]|$)/"];
if (count _head > 0) then {
    private _numbers = (((_head select 0) select 1) select 0) splitString " ,и" apply {parseNumber _x};
    _addressed = true;
    _chosen = _members select {(groupId _x) in _numbers};
    if ((_numbers findIf {private _id = _x; (_chosen findIf {groupId _x == _id}) < 0}) >= 0) then {
        _error = "Не все названные номера есть в строю. Проверьте номера бойцов; приказ не передан.";
    };
} else {
    // splitString works in bytes and each byte of a separator cuts: the second byte of «р» is a byte of a dash.
    private _words = (toString ((toArray _lower) apply { [_x, 32] select (_x in [8211, 8212]) })) splitString " ,:;.!?-";
    private _roles = [["медик","Медик"],["сапёр","Сапёр"],["сапер","Сапёр"],["радист","Радист"],
        ["пулемётчик","Пулемётчик"],["пулеметчик","Пулемётчик"],["марксман","Марксман"],
        ["разведчик","Разведчик"],["штурмовик","Штурмовик"],["заместитель","Заместитель командира"]];
    private _wanted = (_roles select {(_x select 0) in (_words select [0, 4])}) apply {_x select 1};
    if (count _wanted > 0) then {
        _addressed = true;
        _chosen = _members select {(_x getVariable ["A38_sofRole", ""]) in _wanted};
        if ((_wanted findIf {private _role = _x; (_chosen findIf {(_x getVariable ["A38_sofRole", ""]) == _role}) < 0}) >= 0) then {
            _error = "Названного специалиста нет в строю. Приказ не передан остальным.";
        };
    };
};
// A grid is six digits, or two three-digit components, exactly as printed on this map.
private _grids = _lower regexFind ["(?:^|[^0-9])([0-9]{3})[ ,:;/-]*([0-9]{3})(?![0-9])/g"];
if (count _grids > 1) then {_error = "В приказе несколько квадратов. Укажите одну точку.";};
if (count _grids == 1) then {
    private _g = _grids select 0;
    private _gx = (_g select 1) select 0;
    private _gy = (_g select 2) select 0;
    private _pos = [100 * parseNumber _gx + 50, 100 * parseNumber _gy + 50, 0];
    if (mapGridPosition _pos != (_gx + _gy) || {(_pos select 0) > worldSize} || {(_pos select 1) > worldSize}) then {
        _error = "Квадрат не соответствует сетке этой карты. Нужны шесть цифр с карты.";
    } else {
        if (_pos distance2D _player > 5000 || {surfaceIsWater _pos}) then {
            _error = "Точка должна быть на суше, не дальше 5 км от группы.";
        } else {_aim = _pos; _gridBound = true;};
    };
};
if (!_gridBound && {(_lower find "квадрат") >= 0 || {(_lower find "координат") >= 0}}) then {
    _error = "Укажите квадрат шестью цифрами, например 054186.";
};
[_chosen, _aim, _error, _addressed, _gridBound]
