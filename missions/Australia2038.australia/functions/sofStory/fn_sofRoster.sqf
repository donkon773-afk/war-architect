/* Resolve the sergeant and nine role slots once. Returns [leader class, [[role, class, alive], ...]]. */
params ["_origin"];
private _dossier = [_origin] call A38_fnc_sofOrigin;
private _valid = { params ["_c"]; isClass (configFile >> "CfgVehicles" >> _c) && {_c isKindOf "CAManBase"} };
private _i = A38_POOLS findIf { (_x select 0) == _origin && {(_x select 1) == 0} };
private _pool = if (_i < 0) then { [] } else { (A38_POOLS select _i) select 3 };
private _lead = ((_dossier select 3) + (_pool select {
    private _lower = toLower _x;
    (_lower find "teamleader") >= 0 || {(_lower find "squadleader") >= 0} || {(_lower find "_tl") >= 0} || {(_lower find "_sl") >= 0}
}) + _pool + ["B_recon_TL_F"]) select { [_x] call _valid };
private _candidates = ((_dossier select 4) + _pool) select { [_x] call _valid };
private _roles = [
    ["Заместитель командира", ["teamleader", "squadleader", "recontl", "operator_tl", "_tl", "_sl"], "B_recon_TL_F"],
    ["Медик", ["medic", "paramedic"], "B_recon_medic_F"],
    ["Сапёр", ["engineer", "demo", "explosive", "_exp"], "B_recon_exp_F"],
    ["Марксман", ["marksman", "sharpshooter", "recon_m", "sniper"], "B_recon_M_F"],
    ["Радист", ["radio", "jtac", "rto"], "B_recon_JTAC_F"],
    ["Пулемётчик", ["machinegunner", "autorifleman", "_ar_", "_mg"], "B_soldier_AR_F"],
    ["Противотанковый стрелок", ["riflemanat", "rifleman_at", "scoutat", "_lat", "_at"], "B_recon_LAT_F"],
    ["Разведчик", ["scout", "recon_rifleman", "recon_f", "rifleman"], "B_recon_F"],
    ["Штурмовик", ["grenadier", "recongl", "_gl", "fantassin", "rifleman"], "B_Soldier_GL_F"]
];
private _roster = _roles apply {
    _x params ["_role", "_hints", "_fallback"];
    private _match = _candidates findIf {
        private _class = toLower _x;
        (_hints findIf { (_class find _x) >= 0 }) >= 0
    };
    [_role, if (_match >= 0) then { _candidates select _match } else { _fallback }, true]
};
[_lead param [0, "B_recon_TL_F"], _roster]
