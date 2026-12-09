/*
    Australia's ausextras_signs patch declares units[]={"25bullet",130,...,200,600,700}.
    CBA's inventory cache calls toLower on every unit and fails on these numbers.
    Build CBA's cache with a local copy of its installed preload source that ignores non-string units.
    This does not remove any curator addon, modify installed configs, or replace CBA functions.
*/
if (!hasInterface || {!isServer}) exitWith {false};
if(!canSuspend)exitWith{[]spawn ACW_fnc_zeusInventoryCache;false};
if (uiNamespace getVariable ["ACW_zeusInventoryChecked",false] && {!isNil {uiNamespace getVariable "cba_ui_curatorItemCache"}}) exitWith {true};
if(uiNamespace getVariable["ACW_zeusInventoryBusy",false])exitWith{
 waitUntil{uiSleep 0.1;!(uiNamespace getVariable["ACW_zeusInventoryBusy",false])};
 uiNamespace getVariable["ACW_zeusInventoryChecked",false]
};
uiNamespace setVariable["ACW_zeusInventoryBusy",true];
private _provider = uiNamespace getVariable ["cba_common_addons",{}];
private _preload = uiNamespace getVariable ["cba_ui_fnc_preloadCurator",{}];
if (_provider isEqualTo {} || {_preload isEqualTo {}}) exitWith {uiNamespace setVariable["ACW_zeusInventoryBusy",false];false};
private _addons = call _provider;
if !(_addons isEqualType []) exitWith {uiNamespace setVariable["ACW_zeusInventoryBusy",false];false};
private _excluded = [];
{
    private _patch = configFile >> "CfgPatches" >> _x;
    if(isClass _patch)then{
    private _units = getArray (_patch >> "units");
    private _weapons = getArray (_patch >> "weapons");
    private _malformed = (_units findIf {!(_x isEqualType "")}) >= 0;
    // A decorative patch contributes neither weapons nor backpacks to this cache.
    // Never discard a patch containing real inventory items merely to suppress an error.
    private _decorative = count _weapons == 0 && {
        (_units findIf {_x isEqualType "" && {getNumber (configFile >> "CfgVehicles" >> _x >> "isBackpack") == 1}}) < 0
    };
    if (_malformed && {_decorative}) then {_excluded pushBack _x;};
    };
    if(canSuspend && {_forEachIndex mod 50==0})then{uiSleep 0.001;};
} forEach _addons;
if (count _excluded > 0) then {
    // cba_common_addons is compileFinal: never attempt to replace that provider.
    // Read the actually installed implementation, retaining CBA's item categorisation and magazine wells.
    // Apply one exact compatibility correction only to this local invocation, never to the CBA function.
    private _source = preprocessFileLineNumbers "\x\cba\addons\ui\fnc_preloadCurator.sqf";
    private _needle = 'getArray (_patchConfig >> "units")';
    private _offset = _source find _needle;
    if (_offset < 0) exitWith {
        diag_log "[ACW][ZEUS] Inventory compatibility adapter: installed CBA source layout unsupported";
        false
    };
    _source = (_source select [0,_offset]) + '(getArray (_patchConfig >> "units") select {_x isEqualType ""})' + (_source select [_offset+count _needle]);
    // isNil {call ...} forces unscheduled execution: large modsets can block
    // the engine watchdog. Keep this local CBA adapter in the spawned script.
    private _itemNeedle='private _item = toLower _x;';
    private _tail=_source;private _parts=[];private _at=_tail find _itemNeedle;
    while{_at>=0}do{
        _parts pushBack(_tail select[0,_at]);
        _parts pushBack('if(canSuspend && {diag_tickTime>_acwYieldAt})then{uiSleep 0.001;_acwYieldAt=diag_tickTime+0.003;};'+_itemNeedle);
        _tail=_tail select[_at+count _itemNeedle];_at=_tail find _itemNeedle;
    };
    _parts pushBack _tail;
    private _safePreload=compile(_parts joinString "");
    private _acwYieldAt=diag_tickTime;
    diag_log "[ACW][ZEUS] Inventory preload BEGIN scheduled, bounded batches";
    uiNamespace setVariable ["cba_ui_curatorItemCache",nil];
    try {
        with uiNamespace do {call _safePreload;};
    } catch {
        diag_log format ["[ACW][ZEUS] Inventory cache preload exception: %1",_exception];
    };
    diag_log "[ACW][ZEUS] Inventory preload END";
    diag_log format ["[ACW][ZEUS] Inventory cache sanitised non-string units in %1; CBA functions and addons unchanged",_excluded];
};
uiNamespace setVariable ["ACW_zeusInventoryChecked",true];
uiNamespace setVariable ["ACW_zeusInventoryExcluded",_excluded];
uiNamespace setVariable["ACW_zeusInventoryBusy",false];
true
