// Стандартные деревья Zeus. Дополняются только отсутствующие составы из CfgGroups.
NF_zeusGroupTrees = [[275,"West",SX_sideW],[276,"East",SX_sideE],[277,"Indep",SX_sideG],[278,"Civilian",civilian]];

NF_fnc_zeusMissingPresets = {
    params ["_display"];
    private _missing = [];
    {
        _x params ["_id","_sideName","_side"];
        private _tree = _display displayCtrl _id;
        private _native = createHashMap;
        for "_f" from 0 to ((_tree tvCount [0]) - 1) do {
            if (isNull _display) exitWith {};
            uiSleep 0.01;
            private _faction = toLower (_tree tvData [0,_f]);
            for "_c" from 0 to ((_tree tvCount [0,_f]) - 1) do {
                private _category = toLower (_tree tvData [0,_f,_c]);
                for "_g" from 0 to ((_tree tvCount [0,_f,_c]) - 1) do {
                    private _path = [0,_f,_c,_g];
                    if (_tree tvValue _path != -73241) then {
                        _native set [[_faction,_category,toLower (_tree tvData _path)],true];
                    };
                };
            };
        };
        private _sideCfg = configFile >> "CfgGroups" >> _sideName;
        {
            if (isNull _display) exitWith {};
            uiSleep 0.01;
            private _faction = _x;
            {
                private _category = _x;
                {
                    private _key = [toLower configName _faction,toLower configName _category,toLower configName _x];
                    if !(_key in _native) then {
                        private _members = configProperties [_x,"isClass _x && {isText (_x >> 'vehicle')}",true];
                        if (_members isNotEqualTo [] && {_members findIf {!isClass (configFile >> "CfgVehicles" >> getText (_x >> "vehicle"))} < 0}) then {
                            _missing pushBack [_id,_side,[_sideCfg,_faction,_category,_x]];
                        };
                    };
                } forEach ("true" configClasses _category);
            } forEach ("true" configClasses _faction);
        } forEach ("true" configClasses _sideCfg);
    } forEach NF_zeusGroupTrees;
    _missing
};

NF_fnc_zeusPresetNode = {
    params ["_tree","_parent","_cfg","_cache","_added"];
    private _name = configName _cfg;
    private _key = [ctrlIDC _tree,_parent,toLower _name];
    if (_key in _cache) exitWith {_cache get _key};
    private _path = [];
    for "_i" from 0 to ((_tree tvCount _parent) - 1) do {
        private _child = _parent + [_i];
        if (toLower (_tree tvData _child) == toLower _name) exitWith {_path = _child};
    };
    if (_path isEqualTo []) then {
        private _label = getText (_cfg >> "name");
        if (_label == "") then {_label = _name};
        _path = _parent + [_tree tvAdd [_parent,_label]];
        _tree tvSetData [_path,_name];
        _tree tvSetValue [_path,-73241];
        _added pushBack [_tree,+_path,_name];
        if (count _path == 4) then {
            _tree tvSetPicture [_path,getText (_cfg >> "icon")];
        };
    };
    _cache set [_key,_path];
    _path
};

NF_fnc_zeusShowPresets = {
    params ["_display","_search","_presets"];
    private _added = _display getVariable ["NF_zeusAddedPresetNodes",[]];
    // Удаляем с конца: если поиск перезапущен, следующий проход продолжит с оставшихся узлов.
    while {_added isNotEqualTo [] && {!isNull _display}} do {
        (_added deleteAt (count _added - 1)) params ["_tree","_path","_name"];
        if (_tree tvValue _path == -73241 && {_tree tvData _path == _name} && {_tree tvCount _path == 0}) then {
            _tree tvDelete _path;
        };
        if (count _added mod 32 == 0) then { uiSleep 0.01 };
    };
    _display setVariable ["NF_zeusAddedPresetNodes",_added];
    private _cache = createHashMap;
    {
        if (_forEachIndex mod 24 == 23) then { uiSleep 0.01 };
        _x params ["_id","_side","_configs"];
        if (isNull _display) exitWith {};
        if (_search == "" || {_configs findIf {toLower getText (_x >> "name") find _search >= 0 || {toLower configName _x find _search >= 0}} >= 0}) then {
            private _tree = _display displayCtrl _id;
            private _path = [];
            {_path = [_tree,_path,_x,_cache,_added] call NF_fnc_zeusPresetNode} forEach _configs;
        };
    } forEach _presets;
    _display setVariable ["NF_zeusAddedPresetNodes",_added];
};

NF_fnc_zeusSpawnPreset = {
    params ["_logic","_position","_side","_cfg"];
    if (isNull _logic || {!isClass _cfg}) exitWith {grpNull};
    private _group = [ASLToAGL _position,_side,_cfg] call BIS_fnc_spawnGroup;
    if (!isNull _group) then {
        private _objects = units _group;
        {_objects pushBackUnique vehicle _x} forEach units _group;
        if (!isNil "zen_common_fnc_updateEditableObjects") then {
            [_objects,true,_logic,true] call zen_common_fnc_updateEditableObjects;
        } else {
            if (isServer) then {_logic addCuratorEditableObjects [_objects,true]};
        };
    };
    _group
};

NF_fnc_zeusSelectPreset = {
    params ["_tree","_path"];
    if (count _path != 4 || {_tree tvValue _path != -73241} || {isNil "zen_common_fnc_selectPosition"}) exitWith {};
    private _logic = getAssignedCuratorLogic player;
    if (isNull _logic) exitWith {};
    private _cfg = configFile >> "CfgGroups";
    for "_i" from 1 to 4 do {_cfg = _cfg >> (_tree tvData (_path select [0,_i]))};
    if (!isClass _cfg) exitWith {};
    private _side = _tree getVariable "NF_zeusPresetSide";
    // Для классов, пропущенных движком, клик места принимает ZEN. Штатное размещение снимается.
    _tree tvSetCurSel [-1];
    [_logic,{
        params ["_ok","_logic","_position","_args"];
        if (_ok && {_logic isEqualTo getAssignedCuratorLogic player}) then {
            _args params ["_side","_cfg"];
            [_logic,_position,_side,_cfg] spawn NF_fnc_zeusSpawnPreset;
        };
    },[_side,_cfg],getText (_cfg >> "name")] call zen_common_fnc_selectPosition;
};

// Раньше сверка шла одним кадром при каждом открытии. Теперь: только когда открыт список групп, в планировщике
// (движок сам отдаёт ей по 3 мс на кадр), а найденное хранится до выхода из игры.
NF_fnc_zeusRefreshPresets = {
    params ["_display"];
    if (isNull _display) exitWith {};
    // отметка сразу: иначе слежение за поиском перезапускало бы сверку каждые 0,6 с
    _display setVariable ["NF_zeusPresetSearch",toLower ctrlText (_display displayCtrl 283)];
    private _job = _display getVariable ["NF_zeusPresetJob",scriptNull];
    if (!scriptDone _job) then {terminate _job};
    _job = [_display] spawn {
        disableSerialization;
        params ["_display"];
        waitUntil {
            uiSleep 0.4;
            isNull _display || {((missionNamespace getVariable ["RscDisplayCurator_sections",[0,0]]) param [0,0]) == 1}
        };
        if (isNull _display) exitWith {};
        private _search = toLower ctrlText (_display displayCtrl 283);
        if (_search == "" && {(_display displayCtrl 275) tvCount [0] <= 0}) exitWith {};
        private _t0 = diag_tickTime;
        private _key = count (missionNamespace getVariable ["NF_zeusPatches",[]]);
        private _saved = uiNamespace getVariable ["NF_zeusMissingSaved",[-1,[]]];
        private _presets = _saved select 1;
        if ((_saved select 0) != _key) then {
            _presets = [_display] call NF_fnc_zeusMissingPresets;
            if (isNull _display) exitWith {};
            if (_search == "" && {_search == toLower ctrlText (_display displayCtrl 283)}) then {uiNamespace setVariable ["NF_zeusMissingSaved",[_key,_presets]]};
        };
        if (isNull _display || {_search != toLower ctrlText (_display displayCtrl 283)}) exitWith {};
        [_display,_search,_presets] call NF_fnc_zeusShowPresets;
        ["ZEUS",format ["составы: недостающих %1, в фоне за %2 с",count _presets,(diag_tickTime - _t0) toFixed 1]] call NF_fnc_log;
    };
    _display setVariable ["NF_zeusPresetJob",_job];
};

NF_fnc_zeusGroupTrees = {
    params ["_display"];
    if (isNull _display || {_display getVariable ["NF_zeusGroupTreesBound",false]}) exitWith {};
    _display setVariable ["NF_zeusGroupTreesBound",true];
    {
        _x params ["_id","_name","_side"];
        private _tree = _display displayCtrl _id;
        _tree setVariable ["NF_zeusPresetSide",_side];
        _tree ctrlAddEventHandler ["TreeSelChanged",{_this call NF_fnc_zeusSelectPreset}];
    } forEach NF_zeusGroupTrees;
    [_display] call NF_fnc_zeusRefreshPresets;
    [_display] spawn {
        disableSerialization;
        params ["_display"];
        private _searchCtrl = _display displayCtrl 283;
        while {!isNull _searchCtrl} do {
            uiSleep 0.4;
            private _search = toLower ctrlText _searchCtrl;
            if (_search != (_display getVariable ["NF_zeusPresetSearch","#initial"])) then {
                uiSleep 0.2;
                if (!isNull _searchCtrl && {_search == toLower ctrlText _searchCtrl}) then {
                    [_display] call NF_fnc_zeusRefreshPresets;
                };
            };
        };
    };
};

if (hasInterface && {!isNil "CBA_fnc_addEventHandler"} && {isNil "NF_zeusTreesHandler"}) then {
    NF_zeusTreesHandler = ["zen_editor_treesLoaded",{
        params ["_display"];
        if (_display getVariable ["NF_zeusGroupTreesBound",false]) then {
            [_display] call NF_fnc_zeusRefreshPresets;
        } else {
            [_display] call NF_fnc_zeusGroupTrees;
        };
    }] call CBA_fnc_addEventHandler;
};
