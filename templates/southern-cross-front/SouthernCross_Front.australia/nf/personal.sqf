// Личный журнал получателя. Запись ответа из эфира появляется после фактического приёма с учётом помех.
NF_fnc_personalInbox = {
    if (!hasInterface || {isRemoteExecuted && {!(remoteExecutedOwner in [0,2])}}) exitWith {};
    params ["_rows",["_replace",false]];
    if (_replace || {isNil "NF_personalRows"}) then {NF_personalRows = []};
    NF_personalRows append _rows;
    if (count NF_personalRows > 120) then {NF_personalRows deleteRange [0,count NF_personalRows - 120]};
    if (!isNil "NF_fnc_radioUiFeed") then {
        if (NF_rSel == "MINE" && {!isNull (call NF_fnc_radioUiDisplay)}) then {call NF_fnc_radioUiFeed} else {
            if (!_replace) then {NF_radioUnread set ["MINE",(NF_radioUnread getOrDefault ["MINE",0]) + count (_rows select {(_x select 5) == 1})]};
        };
    };
};
if (!isServer) exitWith {};
NF_personalSeq = 0;
NF_personalAir = createHashMap;
NF_personalTags = createHashMap;
NF_fnc_personalTicket = {
    params ["_pl","_link","_from","_id"];
    if (isNull _pl) exitWith {[]};
    NF_personalSeq = NF_personalSeq + 1;
    private _tag = str NF_personalSeq;
    NF_personalAir set [_tag,[_pl,_link,_from,_id,time + 60]];
    [owner _pl,_tag]
};
NF_fnc_personalHeard = {
    params [["_pl",objNull,[objNull]],["_tag","",[""]],["_heard","",[""]]];
    if !([_pl] call NF_fnc_rpOwn) exitWith {};
    private _row = NF_personalAir getOrDefault [_tag,[]];
    if (_row isEqualTo [] || {_pl != (_row select 0)} || {time > (_row select 4)}) exitWith {};
    NF_personalAir deleteAt _tag;
    [_pl,_row select 1,_row select 2,[_heard,400] call NF_fnc_radioCut,_row select 3,1] call NF_fnc_rpRecord;
};
NF_fnc_personalTag = {
    params ["_pl","_gens","_link"];
    NF_personalSeq = NF_personalSeq + 1;
    private _tag = format ["[H%1]",NF_personalSeq];
    NF_personalTags set [_tag,[_pl,+_gens,_link,time + 600]];
    _tag
};
NF_fnc_personalGenReply = {
    params ["_gen","_say","_from"];
    private _t = toUpper (trim _say);
    private _i = _t find "]";
    if (_i < 2 || {_i > 16} || {_t find "[H" != 0}) exitWith {[]};
    private _tag = _t select [0,_i + 1];
    private _req = NF_personalTags getOrDefault [_tag,[]];
    if (_req isEqualTo [] || {!(_gen in (_req select 1))} || {time > (_req select 3)}) exitWith {[]};
    private _remaining = (_req select 1) - [_gen];
    _req set [1,_remaining];
    if (_remaining isEqualTo []) then {NF_personalTags deleteAt _tag};
    [_req select 0,_req select 2,_from,_gen] call NF_fnc_personalTicket
};
[] spawn {
    while {true} do {
        sleep 60;
        {if (time > ((NF_personalAir get _x) select 4)) then {NF_personalAir deleteAt _x}} forEach keys NF_personalAir;
        {if (time > ((NF_personalTags get _x) select 3)) then {NF_personalTags deleteAt _x}} forEach keys NF_personalTags;
    };
};
