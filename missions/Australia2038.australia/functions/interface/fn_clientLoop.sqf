/*
    A38_fnc_clientLoop — redraws local map markers from A38_PUBLIC.
*/
if (!hasInterface) exitWith {};

private _ownerColors = ["ColorWEST", "ColorEAST", "ColorGUER"];
private _stateNames = createHashMapFromArray [
    ["STABLE", "устойчивый контроль"], ["THREATENED", "угроза нападения"], ["SKIRMISH", "локальные столкновения"],
    ["FIGHTING", "активные бои"], ["CONTESTED", "спорный"], ["CAPTURED", "захвачен"],
    ["CONSOLIDATING", "закрепление"], ["RESTORING", "восстановление управления"]
];
private _ownIcons = createHashMapFromArray [["INF", "b_inf"], ["GAR", "b_installation"], ["MOT", "b_motor_inf"], ["MECH", "b_mech_inf"], ["ARM", "b_armor"], ["AIR", "b_air"], ["LOG", "b_support"]];
private _enemyIcons = [["b_inf", "o_inf", "n_inf"], ["b_armor", "o_armor", "n_armor"]];
private _markers = [];
private _lastTime = -1;

while {true} do {
    private _pub = missionNamespace getVariable ["A38_PUBLIC", []];
    if (count _pub > 0 && {(_pub select 0) != _lastTime}) then {
        _lastTime = _pub select 0;
        { deleteMarkerLocal _x; } forEach _markers;
        _markers = [];
        _pub params ["_t", "_date", "_intensity", "_sectors", "_own", "_enemy"];

        {
            _x params ["_id", "_name", "_pos", "_radius", "_owner", "_state", "_control", "_intel"];
            private _area = createMarkerLocal [format ["A38_s_%1", _id], _pos];
            _area setMarkerShapeLocal "ELLIPSE";
            _area setMarkerSizeLocal [_radius, _radius];
            _area setMarkerBrushLocal (["SolidBorder", "Border"] select (_owner < 0));
            _area setMarkerColorLocal (if (_owner >= 0) then { _ownerColors select _owner } else { "ColorGrey" });
            _area setMarkerAlphaLocal 0.35;
            private _label = createMarkerLocal [format ["A38_l_%1", _id], _pos];
            _label setMarkerTypeLocal "mil_dot";
            _label setMarkerColorLocal "ColorBlack";
            private _text = switch (true) do {
                case (_owner == -2): { format ["%1 — нет данных", _name] };
                case (_control >= 0): { format ["%1 — %2, контроль %3%4", _name, _stateNames getOrDefault [_state, _state], _control, "%"] };
                default { format ["%1 — %2 (разведка %3)", _name, _stateNames getOrDefault [_state, _state], _intel] };
            };
            _label setMarkerTextLocal _text;
            _markers append [_area, _label];
        } forEach _sectors;

        {
            _x params ["_fid", "_faction", "_type", "_pct", "_pos", "_order", "_dest"];
            private _m = createMarkerLocal [format ["A38_f_%1", _fid], _pos];
            _m setMarkerTypeLocal (_ownIcons getOrDefault [_type, "b_unknown"]);
            _m setMarkerColorLocal "ColorWEST";
            _m setMarkerTextLocal format ["%1 %2%3", _faction, _pct, "%"];
            _markers pushBack _m;
        } forEach _own;

        {
            _x params ["_side", "_type", "_band", "_pos"];
            private _m = createMarkerLocal [format ["A38_e_%1", _forEachIndex], _pos vectorAdd [60, 60, 0]];
            _m setMarkerTypeLocal ((_enemyIcons select ([0, 1] select (_type in ["MECH", "ARM"]))) select _side);
            _m setMarkerTextLocal format ["~%1 (оценка)", _band];
            _markers pushBack _m;
        } forEach _enemy;
    };
    // The vehicles of the player's group are local here. On a server A38_fnc_serverLoop does this.
    for "_i" from 1 to 2 do {
        if (!isServer) then { [] call A38_fnc_roadMarch; };
        sleep 5;
    };
};
