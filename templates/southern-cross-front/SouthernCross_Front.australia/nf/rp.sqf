// «Южный крест · Фронт» — разговоры с людьми и их память. На сервере хранятся реплики, журнал и досье собеседников.

if (isNil "NF_rpRegistry") then { NF_rpRegistry = createHashMap };
if (isNil "NF_rpContacts") then { NF_rpContacts = createHashMap };

// [юнит] → создать или обновить общую запись персонажа (имя, роль, место, сторона)
NF_fnc_rpEnsureUnit = {
    params [["_u", objNull, [objNull]]];
    if (isNull _u) exitWith { [] };
    private _id = _u getVariable ["NF_npcId", ""];
    private _cid = _u getVariable ["SX_caster", ""];
    if (_id == "" && {_cid isEqualType ""} && {_cid != ""}) then { _id = _cid };
    if (_id == "") then {
        _id = netId _u;
        if (_id == "" || {_id == "0:0"}) then { _id = format ["npc_%1_%2", round (getPosATL _u select 0), round (getPosATL _u select 1)] };
        if (isServer) then { _u setVariable ["NF_npcId", _id, true] };
    };
    private _name = _u getVariable ["NF_npcName", name _u];
    private _side = _u call NF_fnc_sideStr;
    private _job = _u getVariable ["NF_npcJob", ""];
    if (_job == "") then { _job = _u getVariable ["NF_npcRole", ["местный житель", "боец"] select (_side in ["WEST", "EAST", "GUER"])] };
    private _town = _u getVariable ["NF_npcTown", ""];
    if (_town == "") then { _town = ((getPosATL _u) call NF_fnc_nearestTown) select 0 };
    private _chan = _u getVariable ["NF_npcChannel", _u getVariable ["SX_channel", ""]];
    private _age = _u getVariable ["NF_npcAge", 32];
    private _sex = _u getVariable ["NF_npcSex", "m"];
    private _bio = _u getVariable ["NF_npcBio", format ["%1, %2 в районе %3.", _name, _job, _town]];
    private _def = [_id, _name, _job, _town, _side, _chan, _age, _sex, _bio, _bio];
    NF_rpRegistry set [_id, _def];
    if (_chan != "") then { NF_rpContacts set [_chan, _def] };
    if (isServer && {!isNil "NF_rpActors"}) then { NF_rpActors set [_id, _u] };
    _def
};

// id или юнит → запись персонажа [_id, _name, _job, _town, _side, _chan, _age, _sex, _bio, _note] или []
NF_fnc_rpPerson = {
    if (_this isEqualType objNull) exitWith { [_this] call NF_fnc_rpEnsureUnit };
    if !(_this isEqualType "") exitWith { [] };
    private _id = _this;
    if (_id == "") exitWith { [] };
    private _def = NF_rpRegistry getOrDefault [_id, []];
    if (_def isNotEqualTo []) exitWith { _def };
    if (!isNil "SX_casters" && {SX_casters isEqualType createHashMap} && {_id in SX_casters}) exitWith {
        private _c = SX_casters get _id;
        if (_c isEqualType objNull) exitWith { [_c] call NF_fnc_rpEnsureUnit };
        if (_c isEqualType createHashMap) exitWith {
            private _cu = _c getOrDefault ["unit", objNull];
            if (!isNull _cu) exitWith { [_cu] call NF_fnc_rpEnsureUnit };
            private _nm = _c getOrDefault ["name", _id];
            private _jb = _c getOrDefault ["role", _c getOrDefault ["job", "ведущий эфира"]];
            private _tw = _c getOrDefault ["town", ""];
            private _sd = _c getOrDefault ["side", "CIV"];
            private _ch = _c getOrDefault ["channel", _c getOrDefault ["freq", ""]];
            private _ag = _c getOrDefault ["age", 35];
            private _sx = _c getOrDefault ["sex", "m"];
            private _bi = format ["%1, %2.", _nm, _jb];
            private _r = [_id, _nm, _jb, _tw, _sd, _ch, _ag, _sx, _bi, _bi];
            NF_rpRegistry set [_id, _r];
            if (_ch != "") then { NF_rpContacts set [_ch, _r] };
            _r
        };
        []
    };
    private _found = objNull;
    {
        if ((_x getVariable ["NF_npcId", ""]) == _id || {str (_x getVariable ["SX_caster", ""]) == _id}) exitWith { _found = _x };
    } forEach allUnits;
    if (!isNull _found) exitWith { [_found] call NF_fnc_rpEnsureUnit };
    []
};

// ключ радиоканала → запись персонажа на этой частоте или []
NF_fnc_rpContactOn = {
    if !(_this isEqualType "") exitWith { [] };
    private _key = switch (_this) do { case "C_guard": { "C_atc" }; default { _this } };
    if (_key == "") exitWith { [] };
    private _def = NF_rpContacts getOrDefault [_key, []];
    if (_def isNotEqualTo []) exitWith { _def };
    private _found = [];
    {
        if ((_y param [5, ""]) == _key) exitWith { _found = _y };
    } forEach NF_rpRegistry;
    if (_found isNotEqualTo []) exitWith {
        NF_rpContacts set [_key, _found];
        _found
    };
    if (!isNil "SX_casters") then {
        if (SX_casters isEqualType createHashMap) then {
            {
                private _c = _y;
                if (_c isEqualType createHashMap && {(_c getOrDefault ["channel", _c getOrDefault ["freq", ""]]) == _key}) exitWith {
                    _found = _x call NF_fnc_rpPerson;
                };
                if (_c isEqualType objNull && {!isNull _c} && {(_c getVariable ["SX_channel", _c getVariable ["NF_npcChannel", ""]]) == _key}) exitWith {
                    _found = [_c] call NF_fnc_rpEnsureUnit;
                };
            } forEach SX_casters;
        };
        if (_found isEqualTo [] && {SX_casters isEqualType []}) then {
            {
                if (_x isEqualType createHashMap && {(_x getOrDefault ["channel", _x getOrDefault ["freq", ""]]) == _key}) exitWith {
                    private _u = _x getOrDefault ["unit", objNull];
                    if (!isNull _u) then { _found = [_u] call NF_fnc_rpEnsureUnit };
                };
            } forEach SX_casters;
        };
    };
    if (_found isNotEqualTo []) then { NF_rpContacts set [_key, _found] };
    _found
};

NF_fnc_rpOwn = {
    params ["_pl"];
    !isNull _pl && {isPlayer _pl} && {alive _pl} && {
        !isRemoteExecuted || {remoteExecutedOwner in [0, 2, owner _pl]}
    }
};

NF_fnc_rpPlayerKey = {
    private _uid = getPlayerUID _this;
    if (_uid == "") then { ["eden", str (owner _this)] select isMultiplayer } else { _uid }
};

// Клиент получает только собственную историю личных разговоров.
NF_fnc_rpInbox = {
    if (!hasInterface || {isRemoteExecuted && {!(remoteExecutedOwner in [0, 2])}}) exitWith {};
    params ["_rows", ["_replace", false]];
    if (isNil "NF_rpLocalFeed" || {_replace}) then { NF_rpLocalFeed = [] };
    NF_rpLocalFeed append _rows;
    if (count NF_rpLocalFeed > 100) then { NF_rpLocalFeed deleteRange [0, count NF_rpLocalFeed - 100] };
    if (!isNil "NF_fnc_radioUiFeed" && {!isNil "NF_rSel"} && {NF_rSel == "LOCAL"}) then { call NF_fnc_radioUiFeed };
};

NF_fnc_rpActorFeed = {
    if (!hasInterface || {isRemoteExecuted && {!(remoteExecutedOwner in [0, 2])}}) exitWith {};
    params ["_u", "_rows"];
    if (isNull _u) exitWith {};
    _u setVariable ["NF_talkFeed", _rows];
    if (!isNil "NF_fnc_talkRedraw") then { call NF_fnc_talkRedraw };
};

NF_fnc_rpLocalTarget = {
    private _u = call NF_fnc_talkPick;
    if (!isNull _u) exitWith { _u };
    private _near = player nearEntities ["CAManBase", NF_talk_cfg get "dist"];
    private _ranked = [];
    { if ([_x, player] call NF_fnc_talkEligible) then { _ranked pushBack [player distance _x, _forEachIndex] } } forEach _near;
    _ranked sort true;
    if (_ranked isEqualTo []) then { objNull } else { _near select ((_ranked select 0) select 1) }
};

// [текст, всем] → сказать людям рядом; ответ — строка для игрока и удалось ли
NF_fnc_rpLocalSay = {
    params ["_text", ["_all", false]];
    private _armed = (currentWeapon player != "") && {!weaponLowered player};
    private _squad = (units group player) select { !isPlayer _x && {(player distance _x) <= (NF_talk_cfg get "dist")} && {[_x, player] call NF_fnc_talkEligible} };
    if ((_all || {_text call NF_fnc_talkToAll}) && {_squad isNotEqualTo []}) exitWith {
        private _l = _squad apply { [player distance _x, _x] };
        _l sort true;
        [player, _l apply { _x select 1 }, _text, _armed, [(_l select 0) select 1] call NF_fnc_obAim] remoteExec ["NF_fnc_talkAskAll", 2];
        [format ["Сказано бойцам рядом: %1", count _l], true]
    };
    private _people = ((player nearEntities ["CAManBase", NF_talk_cfg get "dist"]) select { [_x, player] call NF_fnc_talkEligible }) + _squad;
    _people = _people arrayIntersect _people;
    private _u = [_people, _text] call NF_fnc_talkNamed;
    if (isNull _u) then { _u = call NF_fnc_rpLocalTarget };
    if (isNull _u) exitWith { [format ["Рядом никого: собеседник должен быть не дальше %1 м.", NF_talk_cfg get "dist"], false] };
    [player, _u, _text, _armed, [_u] call NF_fnc_obAim] remoteExec ["NF_fnc_talkAsk", 2];
    [format ["Собеседник · %1", _u getVariable ["NF_npcName", name _u]], true]
};

if (hasInterface) then {
    addMissionEventHandler ["HandleChatMessage", {
        params ["_channel", "_owner", "_from", "_text", "_person", "_name", "_strId", "_forced", "_playerMessage"];
        if (_channel == 5 && {_playerMessage} && {_person isEqualTo player} && {(_text call NF_fnc_talkLower) find "нпс:" == 0}) then {
            [_text select [count "нпс:"]] spawn {
                params ["_message"];
                ([trim _message] call NF_fnc_rpLocalSay) params ["_note", "_ok"];
                if (!_ok) then { systemChat _note };
            };
        };
        nil
    }];
    [] spawn {
        waitUntil { sleep 1; !isNull player };
        [player] remoteExecCall ["NF_fnc_rpHistory", 2];
    };
};

NF_fnc_rpRestorePylons = {
    params ["_vehicle", "_saved"];
    if (!local _vehicle || {isRemoteExecuted && {!(remoteExecutedOwner in [0, 2])}}) exitWith {};
    {
        _x params ["_index", "_name", "_turret", "_mag", "_ammo"];
        if (_mag == "" || {_mag in (_vehicle getCompatiblePylonMagazines _index)}) then {
            _vehicle setPylonLoadout [_index, _mag, false, _turret];
            if (_mag != "") then { _vehicle setAmmoOnPylon [_index, _ammo] };
        };
    } forEach _saved;
};

if (!isServer) exitWith {};

NF_rpPeople = createHashMap;         // id → [состояние, доверие, погиб, урон]
NF_rpActors = createHashMap;         // id → живой объект собеседника
NF_rpMemory = createHashMap;         // ключ игрока и NPC → последние реплики
NF_rpJournal = createHashMap;        // ключ игрока → [час, канал, говорящий, текст, id NPC, кто говорит]
NF_rpEvents = [];                    // [час, город, текст]
NF_rpHistoryAt = createHashMap;
NF_rpTalkAt = createHashMap;
NF_talkSequence = 0;

NF_fnc_rpState = {
    NF_rpPeople getOrDefault [_this, ["open", 0, false, 0], true]
};

NF_fnc_rpProtect = {
    params ["_u"];
    if (isNull _u) exitWith {};
    [_u, "setCaptive", true] call NF_fnc_netCall;
    _u setVariable ["NF_utilProtected", true, true];
    _u setVariable ["ace_medical_allowDamage", false, true];
    [_u, true] remoteExecCall ["NF_fnc_utilProtect", 0, format ["NF_rpProtect_%1", netId _u]];
};

NF_fnc_rpRelease = {
    params ["_u"];
    if (isNull _u) exitWith {};
    _u setVariable ["NF_utilProtected", false, true];
    _u setVariable ["ace_medical_allowDamage", nil, true];
    [_u, false] remoteExecCall ["NF_fnc_utilProtect", 0, format ["NF_rpProtect_%1", netId _u]];
};

// Найти живого юнита по id записи или из текущего ожидающего разговора
NF_fnc_rpResolveUnit = {
    params ["_pl", "_id"];
    if (_id isEqualType objNull) exitWith { _id };
    if (_id == "") exitWith { objNull };
    private _u = NF_rpActors getOrDefault [_id, objNull];
    if (!isNull _u) exitWith { _u };
    if (!isNull _pl && {!isNil "NF_talk_pending"}) then {
        private _pkey = _pl call NF_fnc_rpPlayerKey;
        private _pid = format ["%1_%2_%3", missionNamespace getVariable ["NF_talk_game", ""], _pkey, _id];
        private _pend = NF_talk_pending getOrDefault [_pid, createHashMap];
        _u = _pend getOrDefault ["unit", objNull];
        if (!isNull _u) exitWith { NF_rpActors set [_id, _u]; _u };
    };
    private _near = if (!isNull _pl) then { _pl nearEntities ["CAManBase", 120] } else { [] };
    private _idx = _near findIf { (_x getVariable ["NF_npcId", ""]) == _id || {netId _x == _id} || {str (_x getVariable ["SX_caster", ""]) == _id} };
    if (_idx >= 0) exitWith {
        _u = _near select _idx;
        [_u] call NF_fnc_rpEnsureUnit;
        _u
    };
    _u = objectFromNetId _id;
    if (!isNull _u && {_u isKindOf "CAManBase"}) exitWith {
        [_u] call NF_fnc_rpEnsureUnit;
        _u
    };
    objNull
};

NF_fnc_rpEvent = {
    params ["_town", "_text"];
    NF_rpEvents pushBack [dayTime, _town, _text];
    if (count NF_rpEvents > 100) then { NF_rpEvents deleteAt 0 };
    ["RP", _text] call NF_fnc_log;
};

NF_fnc_rpRecord = {
    params ["_pl", "_link", "_from", "_text", "_id", "_role"];
    if (isNull _pl) exitWith {};
    private _u = [_pl, _id] call NF_fnc_rpResolveUnit;
    if (!isNull _u) then {
        private _ens = [_u] call NF_fnc_rpEnsureUnit;
        if (_id == "" && {_ens isNotEqualTo []}) then { _id = _ens select 0 };
    } else {
        if (_id != "" && {!(_id in ["receipt", "radio", "hqdesk"])} && {(_id call NF_fnc_rpPerson) isEqualTo []}) then {
            private _nearT = ((getPosATL _pl) call NF_fnc_nearestTown) select 0;
            private _spk = if (_role in ["player", "self"] || {_from == name _pl}) then { _id } else { _from };
            private _def = [_id, _spk, _role, _nearT, "CIV", ["", _link] select (_link != "LOCAL"), 32, "m", format ["%1, район %2.", _spk, _nearT], ""];
            NF_rpRegistry set [_id, _def];
            if (_link != "LOCAL" && {_link != ""}) then { NF_rpContacts set [_link, _def] };
        };
    };
    private _key = _pl call NF_fnc_rpPlayerKey;
    private _rows = NF_rpJournal getOrDefault [_key, []];
    private _row = [dayTime, _link, _from, _text, _id, _role];
    _rows pushBack _row;
    if (count _rows > 120) then { _rows deleteRange [0, count _rows - 120] };
    NF_rpJournal set [_key, _rows];
    [[_row], false] remoteExecCall ["NF_fnc_personalInbox", _pl];
    if (_id != "" && {!(_id in ["receipt", "radio"])}) then {
        private _historyKey = format ["%1_%2", _key, _id];
        private _memory = NF_rpMemory getOrDefault [_historyKey, []];
        _memory pushBack _row;
        if (count _memory > 8) then { _memory deleteAt 0 };
        NF_rpMemory set [_historyKey, _memory];
    };
    if (_link == "LOCAL") then { [[[_row select 0, _from, _text]], false] remoteExecCall ["NF_fnc_rpInbox", _pl] };
};

NF_fnc_rpHistory = {
    params ["_pl"];
    if !([_pl] call NF_fnc_rpOwn) exitWith {};
    private _key = _pl call NF_fnc_rpPlayerKey;
    if (time < (NF_rpHistoryAt getOrDefault [_key, -1])) exitWith {};
    NF_rpHistoryAt set [_key, time + 2];
    [NF_rpJournal getOrDefault [_key, []], true] remoteExecCall ["NF_fnc_personalInbox", _pl];
    private _rows = (NF_rpJournal getOrDefault [_key, []]) select { (_x select 1) == "LOCAL" };
    [_rows apply { [_x select 0, _x select 2, _x select 3] }, true] remoteExecCall ["NF_fnc_rpInbox", _pl];
};

NF_fnc_rpContext = {
    params ["_pl", "_id", "_town", "_link"];
    private _u = [_pl, _id] call NF_fnc_rpResolveUnit;
    if (!isNull _u) then {
        private _ens = [_u] call NF_fnc_rpEnsureUnit;
        if (_id == "" && {_ens isNotEqualTo []}) then { _id = _ens select 0 };
        if (_town == "") then { _town = _ens param [3, ""] };
    };
    if (_town == "" && {!isNull _pl}) then { _town = ((getPosATL _pl) call NF_fnc_nearestTown) select 0 };
    private _pkey = _pl call NF_fnc_rpPlayerKey;
    private _rows = NF_rpMemory getOrDefault [format ["%1_%2", _pkey, _id], []];
    if (_rows isEqualTo []) then {
        _rows = (NF_rpJournal getOrDefault [_pkey, []]) select { (_x select 4) == _id };
    };
    private _facts = [format ["Текущий район собеседника: %1.", _town]];
    if (!isNil "SX_wx" && {SX_wx isEqualType []} && {count SX_wx > 1}) then {
        _facts pushBack format ["Погода сейчас: %1.", SX_wx select 1];
    };
    if (_link != "LOCAL") then {
        _facts pushBack "Это радиосвязь. Собеседник слышит только голос в эфире, физического контакта нет. Говори от своего имени и по обстановке.";
    };
    private _refPos = if (!isNull _u) then {
        _u
    } else {
        private _ti = NF_towns findIf { (_x select 0) == _town };
        if (_ti >= 0) then {
            private _tp = (NF_towns select _ti) select 1;
            [_tp select 0, _tp select 1, 0]
        } else {
            if (!isNull _pl) then { _pl } else { [0, 0, 0] }
        }
    };
    if (!isNil "SX_fnc_eventsNear") then {
        private _nearEv = [_refPos, 5000, 2400] call SX_fnc_eventsNear;
        if (count _nearEv > 5) then { _nearEv = _nearEv select [0, 5] };
        {
            _facts pushBack format ["Свежее событие рядом: %1", [_x] call SX_fnc_eventLine];
        } forEach _nearEv;
    };
    if (!isNull _u && {!isNil {_u getVariable "SX_caster"}} && {!isNil "SX_fnc_casterMemory"}) then {
        private _cmem = [_u] call SX_fnc_casterMemory;
        if (_cmem isEqualType "") then { _cmem = if (_cmem == "") then { [] } else { [_cmem] } };
        if (_cmem isEqualType []) then {
            {
                if (_x isEqualType "" && {_x != ""}) then {
                    _facts pushBack format ["Ты говорил в эфире: %1", _x];
                };
            } forEach _cmem;
        };
    };
    private _events = NF_rpEvents select { (_x select 1) in ["", _town] };
    _facts append ((_events select [(count _events - 4) max 0]) apply { format ["Сводка района: %1", _x select 2] });
    _facts append ((_rows select [(count _rows - 7) max 0]) apply { format ["Предыдущий разговор, %1: %2", _x select 2, _x select 3] });
    private _def = _id call NF_fnc_rpPerson;
    if (_def isNotEqualTo []) then {
        private _bio = _def param [8, ""];
        if (_bio != "") then { _facts pushBack format ["О собеседнике: %1", _bio] };
    };
    _facts
};

NF_fnc_rpTalkSlot = {
    params ["_pl", "_npcId"];
    private _pkey = _pl call NF_fnc_rpPlayerKey;
    private _id = format ["%1_%2_%3", NF_talk_game, _pkey, _npcId];
    if (time < (NF_rpTalkAt getOrDefault [_pkey, -1]) ||
        {!((NF_talk_pending getOrDefault [_id, createHashMap]) getOrDefault ["done", true])}) exitWith { "" };
    NF_rpTalkAt set [_pkey, time + 2];
    _id
};

NF_fnc_rpRadioReply = {
    params ["_p", "_say"];
    private _pl = _p get "player";
    private _id = _p get "npc";
    if (isNull _pl || {!alive _pl} || {(_id call NF_fnc_rpState) select 2}) exitWith { "gone" };
    private _link = _p get "link";
    private _r = _link call NF_fnc_netFreq;
    private _def = _id call NF_fnc_rpPerson;
    private _who = if (_def isNotEqualTo []) then { _def select 1 } else { _id };
    private _ticket = [_pl, _link, _who, _id] call NF_fnc_personalTicket;
    [_r select 2, _r select 6, _who, _say, "", _link, _ticket] call NF_fnc_radioEmit;
    [true, "Передача завершена."] remoteExecCall ["NF_fnc_radioReply", _pl];
    "ok"
};

NF_fnc_rpRadioAsk = {
    params ["_pl", "_key", "_text", "_sent"];
    if (isNull _pl || {isRemoteExecuted && {remoteExecutedOwner != owner _pl}}) exitWith {};
    private _def = _key call NF_fnc_rpContactOn;
    if (_def isEqualTo []) exitWith { [false, "На этой частоте сейчас некому ответить лично."] remoteExecCall ["NF_fnc_radioReply", _pl] };
    _def params ["_npc", "_who", "_job", "_town", "_side", "_chan", "_age", "_sex"];
    private _u = [_pl, _npc] call NF_fnc_rpResolveUnit;
    if (((_npc call NF_fnc_rpState) select 2) || {!isNull _u && {!alive _u}}) exitWith {
        [false, format ["%1 больше не выходит на связь.", _who]] remoteExecCall ["NF_fnc_radioReply", _pl]
    };
    private _id = [_pl, _npc] call NF_fnc_rpTalkSlot;
    if (_id == "") exitWith { [false, "Подождите окончания предыдущей передачи."] remoteExecCall ["NF_fnc_radioReply", _pl] };
    private _r = _key call NF_fnc_netFreq;
    [_r select 2, _r select 6, name _pl, _sent, "", _key] call NF_fnc_radioEmit;
    NF_talkSequence = NF_talkSequence + 1;
    private _seq = NF_talkSequence;
    NF_talk_pending set [_id, createHashMapFromArray [
        ["seq", _seq], ["unit", _u], ["player", _pl], ["npc", _npc], ["link", _key],
        ["text", _text], ["t", time], ["done", false]
    ]];
    [true, format ["%1, приём…", _who]] remoteExecCall ["NF_fnc_radioReply", _pl];
    private _fallback = format ["%1 на связи, район %2. Слышимость рабочая.", _who, [_town, "на месте"] select (_town == "")];
    if (time - (missionNamespace getVariable ["NF_talkAlive", -1e6]) >= 60) exitWith {
        [_id, _seq, _fallback] spawn { sleep 1; [_this select 0, _this select 1, _this select 2, [], true] call NF_fnc_talkReply };
    };
    private _json = [
        ["id", _id], ["seq", _seq], ["t", round time], ["game", NF_talk_game], ["player", name _pl], ["text", _text],
        ["npc", createHashMapFromArray [
            ["name", _who], ["role", ["soldier", "civilian"] select (_side == "CIV")],
            ["job", _job], ["town", _town], ["side", _side], ["sex", _sex], ["age", _age], ["mood", 0]
        ]],
        ["facts", [_pl, _npc, _town, _key] call NF_fnc_rpContext],
        ["phase", 2], ["can", []], ["items", []], ["marks", 0]
    ] call NF_fnc_jsonPairs;
    [_id, _seq, _json] call NF_fnc_talkEmit;
    [_id, _seq, _fallback] spawn { sleep 40; [_this select 0, _this select 1, _this select 2, [], true] call NF_fnc_talkReply };
};

NF_townHooks pushBack {
    params ["_town", "_new", "_old"];
    [_town, format ["В районе %1 сменился контроль: %2 → %3. Обстановку на дорогах уточняйте на месте.", _town, _old, _new]] call NF_fnc_rpEvent;
};

addMissionEventHandler ["EntityKilled", {
    params ["_u"];
    private _id = _u getVariable ["NF_npcId", ""];
    if (_id == "") then {
        private _cid = _u getVariable ["SX_caster", ""];
        if (_cid isEqualType "" && {_cid != ""}) then { _id = _cid };
    };
    if (_id != "" && {_id in NF_rpRegistry}) then {
        private _st = _id call NF_fnc_rpState;
        _st set [2, true];
        _st set [3, 1];
        NF_rpActors deleteAt _id;
        private _def = NF_rpRegistry get _id;
        [_def param [3, ""], format ["%1 (%2) погиб.", _def param [1, _id], _def param [2, "житель"]]] call NF_fnc_rpEvent;
    };
}];

[] spawn {
    waitUntil { sleep 2; !isNil "NF_talk_pending" };
    while { (missionNamespace getVariable ["NF_winner", ""]) == "" } do {
        {
            private _p = NF_talk_pending get _x;
            if (time - (_p get "t") > 210) then { NF_talk_pending deleteAt _x };
        } forEach (keys NF_talk_pending);
        sleep 7;
    };
};
