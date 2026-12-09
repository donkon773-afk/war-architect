// «Южный крест · Фронт» — спецподразделения: бонусы бойцам командира роли special (хаб: Южный крест → Командующие).
// Бойцы: абсолютная выносливость, высокая меткость и навыки, максимум скрытности, бесшумное оружие, ПНВ и тепловизор,
// лучшие по защите шлем и жилет своей стороны, скорость передвижения ×1.5.
//
// Как узнаём спецов. Роль special ядро в миссию не передаёт, поэтому у её командира в конфиге партии база — нейтральная
// фракция USAF (tools\southcross_config.py: ROLE_TEMPLATES, у USAF нет пехоты, машин и вертолётов). Командир с faction == "USAF" — спец.
// Его бойцов узнаём по метке A3W_gen (её ставит fn_spawnBuy на группу и на каждого бойца).
//
// Что где выполняется. Сервер каждые 10 секунд просматривает бойцов и зовёт SX_fnc_specialApply там, где боец локален
// (remoteExec на сам объект: ИИ может уйти на безголовый клиент или к игроку). Почти все команды ниже — локальные (AL/EL), иначе не сработают.
// Сменился владелец бойца — применяем заново (метка SX_specOwner).
//
// Не проверено в игре: правки внесены по справочнику команд и индексу классов, пробного запуска миссии не было.

SX_specialFaction = "USAF";
SX_specialCache = createHashMap;            // подобранное снаряжение (считаем один раз на машину): ключи "sup_<оружие>", "ti_<оружие>", "head_<сторона>", "vest_<сторона>", "nvg"

// Лучший по параметру класс из CfgWeapons: [тип ItemInfo, путь к защите, сторона (0–3), предел «разумной» защиты]. Возвращает [класс, защита].
SX_fnc_specialBestArmor = {
    params ["_type", "_zone", "_sideId", "_cap"];
    private _key = format ["%1_%2_%3", _type, _zone, _sideId];
    if (_key in SX_specialCache) exitWith { SX_specialCache get _key };
    private _best = ["", 0];
    {
        private _info = _x >> "ItemInfo";
        if (getNumber (_x >> "scope") == 2 && {getNumber (_info >> "type") == _type} && {_sideId in getArray (_info >> "modelSides")}) then {
            private _arm = getNumber (_info >> "HitpointsProtectionInfo" >> _zone >> "armor");
            if (_arm > (_best select 1) && {_arm <= _cap}) then { _best = [configName _x, _arm] };
        };
    } forEach ("true" configClasses (configFile >> "CfgWeapons"));
    SX_specialCache set [_key, _best];
    _best
};

// Подбор пары (глушитель, тепловизионный прицел) под оружие: [muzzle, optic] или "" если подходящего нет.
SX_fnc_specialWeaponKit = {
    params ["_wp"];
    if (_wp == "") exitWith { ["", ""] };
    private _key = "kit_" + _wp;
    if (_key in SX_specialCache) exitWith { SX_specialCache get _key };
    private _sup = ""; private _supCoef = 0.8;       // глушитель — слот muzzle (тип 101) с самым малым слышимым выстрелом, не мягче 0.8
    private _ti = "";
    {
        private _cfg = configFile >> "CfgWeapons" >> _x;
        private _info = _cfg >> "ItemInfo";
        private _t = getNumber (_info >> "type");
        if (_t == 101) then {
            private _a = getNumber (_info >> "AmmoCoef" >> "audibleFire");
            if (_a < _supCoef) then { _supCoef = _a; _sup = _x };
        };
        if (_t == 201 && {_ti == ""}) then {      // оптика (тип 201), у которой есть режим тепловизора
            private _item = _x;
            {
                private _modes = getArray (_x >> "visionMode") apply { toLower _x };
                if ("ti" in _modes) exitWith { _ti = _item };
            } forEach ("true" configClasses (_info >> "OpticsModes"));
        };
    } forEach (compatibleItems _wp);
    private _res = [_sup, _ti];
    SX_specialCache set [_key, _res];
    _res
};

// Ночное видение с тепловизором (тип 616, режим TI в visionMode); если такого нет — обычный ПНВ.
SX_fnc_specialNvg = {
    if ("nvg" in SX_specialCache) exitWith { SX_specialCache get "nvg" };
    private _pick = "NVGoggles";
    {
        private _modes = getArray (_x >> "visionMode") apply { toLower _x };
        if (getNumber (_x >> "scope") == 2 && {getNumber (_x >> "ItemInfo" >> "type") == 616} && {"ti" in _modes}) exitWith { _pick = configName _x };
    } forEach ("true" configClasses (configFile >> "CfgWeapons"));
    SX_specialCache set ["nvg", _pick];
    _pick
};

// Экипировка бойца одним setUnitLoadout: содержимое жилета, рюкзака и патроны остаются, меняются только классы.
SX_fnc_specialGear = {
    params ["_u"];
    private _sid = (side group _u) call BIS_fnc_sideID;
    private _l = getUnitLoadout _u;
    if (count _l < 10) exitWith {};
    // основное оружие и пистолет: глушитель и тепловизионный прицел, если подходят
    {
        private _idx = _x;
        private _w = _l select _idx;
        if (_w isEqualType [] && {count _w >= 4} && {(_w select 0) != ""}) then {
            private _kit = [_w select 0] call SX_fnc_specialWeaponKit;
            if ((_kit select 0) != "") then { _w set [1, _kit select 0] };
            if (_idx == 0 && {(_kit select 1) != ""}) then { _w set [3, _kit select 1] };
        };
    } forEach [0, 2];
    // жилет и шлем: лучшие по защите для стороны бойца (только если лучше нынешних)
    // экипаж техники (водитель, пилот, наводчик, командир машины) шлем и жилет не меняет: у него свои, под кабину
    private _role = (assignedVehicleRole _u) param [0, ""];
    if !(_role in ["driver", "gunner", "commander"]) then {
        private _vest = [701, "Chest", _sid, 40] call SX_fnc_specialBestArmor;
        private _helm = [605, "Head", _sid, 12] call SX_fnc_specialBestArmor;
        private _vArr = _l select 4;
        private _vCls = if (_vArr isEqualTo []) then { "" } else { _vArr select 0 };
        private _curV = getNumber (configFile >> "CfgWeapons" >> _vCls >> "ItemInfo" >> "HitpointsProtectionInfo" >> "Chest" >> "armor");
        private _curH = getNumber (configFile >> "CfgWeapons" >> (_l select 6) >> "ItemInfo" >> "HitpointsProtectionInfo" >> "Head" >> "armor");
        if ((_vest select 0) != "" && {(_vest select 1) > _curV} && {_vArr isNotEqualTo []}) then { _vArr set [0, _vest select 0] };
        if ((_helm select 0) != "" && {(_helm select 1) > _curH}) then { _l set [6, _helm select 0] };
    };
    // ПНВ с тепловизором в слот ночного видения
    private _items = _l select 9;
    if (count _items >= 6) then { _items set [5, call SX_fnc_specialNvg] };
    _u setUnitLoadout _l;
};

// Все бонусы бойцу; выполняется там, где боец локален.
SX_fnc_specialApply = {
    params [["_u", objNull, [objNull]]];
    if (isNull _u || {!alive _u} || {!local _u}) exitWith {};
    { _u setSkill [_x, 1] } forEach ["aimingAccuracy", "aimingShake", "aimingSpeed", "spotDistance", "spotTime", "courage", "reloadSpeed", "commanding", "general"];
    _u enableStamina false;                     // выносливость не расходуется
    _u setCustomAimCoef 0;                      // нет раскачки прицела от нагрузки
    _u setUnitRecoilCoefficient 0.4;            // отдача втрое мягче
    _u setAnimSpeedCoef 1.5;                    // скорость движения ×1.5
    _u allowFleeing 0;
    _u setUnitTrait ["camouflageCoef", 0.25];   // заметность вчетверо ниже
    _u setUnitTrait ["audibleCoef", 0.25];      // слышимость вчетверо ниже
    _u setUnitTrait ["loadCoef", 0.5];          // снаряжение «весит» вдвое меньше
    [_u] call SX_fnc_specialGear;
};

if (isServer) then {
    [] spawn {
        waitUntil { uiSleep 5; !isNil "A3W_gens" };
        while { true } do {
            private _ids = [];
            { if ((_y getOrDefault ["faction", ""]) == SX_specialFaction) then { _ids pushBack _x } } forEach A3W_gens;
            if (_ids isNotEqualTo []) then {
                {
                    private _u = _x;
                    private _gid = (group _u) getVariable ["A3W_gen", _u getVariable ["A3W_gen", ""]];
                    if (_gid in _ids && {alive _u} && {!isPlayer _u} && {owner _u != (_u getVariable ["SX_specOwner", -1])}) then {
                        _u setVariable ["SX_specOwner", owner _u, true];
                        [_u] remoteExec ["SX_fnc_specialApply", _u];
                    };
                } forEach (allUnits select { _x isKindOf "CAManBase" });
            };
            uiSleep 10;
        };
    };
};
