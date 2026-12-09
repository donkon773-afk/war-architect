// Сборка PBO (без сжатия и подписи) и серверный аддон-балансир @A3Opt_HC, который в него пакуется.
// Аддон — наш собственный код: серверный скрипт раздаёт группы ИИ headless-клиентам.
use std::path::Path;

/// PBO в памяти: заголовок Vers с prefix, записи без сжатия, SHA-1 в конце.
pub fn build_pbo(prefix: &str, files: &[(&str, &[u8])]) -> Vec<u8> {
    let mut out: Vec<u8> = Vec::new();
    let u32le = |v: u32, o: &mut Vec<u8>| o.extend_from_slice(&v.to_le_bytes());
    out.push(0);
    u32le(0x5665_7273, &mut out);
    for _ in 0..4 {
        u32le(0, &mut out);
    }
    out.extend_from_slice(b"prefix\0");
    out.extend_from_slice(prefix.as_bytes());
    out.push(0);
    out.push(0);
    for (name, data) in files {
        out.extend_from_slice(name.as_bytes());
        out.push(0);
        u32le(0, &mut out); // без сжатия
        u32le(data.len() as u32, &mut out);
        u32le(0, &mut out);
        u32le(0, &mut out);
        u32le(data.len() as u32, &mut out);
    }
    out.push(0);
    for _ in 0..5 {
        u32le(0, &mut out);
    }
    for (_, data) in files {
        out.extend_from_slice(data);
    }
    let digest = sha1_smol::Sha1::from(&out).digest().bytes();
    out.push(0);
    out.extend_from_slice(&digest);
    out
}

pub fn write_pbo(path: &Path, prefix: &str, files: &[(&str, &[u8])]) -> std::io::Result<()> {
    if let Some(d) = path.parent() {
        std::fs::create_dir_all(d)?;
    }
    std::fs::write(path, build_pbo(prefix, files))
}

/// Перечитывает собранный PBO нашим читателем: сверяет SHA-1 в хвосте и возвращает имена файлов.
pub fn verify_pbo(path: &Path) -> Result<Vec<String>, String> {
    let b = std::fs::read(path).map_err(|e| e.to_string())?;
    if b.len() < 21 {
        return Err("слишком короткий файл".into());
    }
    if sha1_smol::Sha1::from(&b[..b.len() - 21]).digest().bytes() != b[b.len() - 20..] {
        return Err("контрольная сумма не сходится".into());
    }
    let p = crate::pbo_read::Pbo::parse(b)?;
    for e in &p.entries {
        p.read(e)?;
    }
    Ok(p.entries.iter().map(|e| e.name.clone()).collect())
}

pub const ADDON_PREFIX: &str = "a3opt_hc";

pub const CONFIG_CPP: &str = r#"class CfgPatches
{
    class a3opt_hc
    {
        name = "A3 Optimizer 2 - headless client balancer";
        author = "A3 Optimizer";
        units[] = {};
        weapons[] = {};
        requiredVersion = 2.0;
        requiredAddons[] = {"A3_Functions_F"};
    };
};
class CfgFunctions
{
    class A3OPT
    {
        class hc
        {
            file = "\a3opt_hc";
            class init { postInit = 1; };
        };
    };
};
"#;

/// Имя публичной переменной-сводки: массив [имя HC, owner, число групп, вес] по каждому HC в игре.
pub const STATE_VAR: &str = "A3OPT_hcState";

pub const FN_INIT_SQF: &str = r#"// A3 Optimizer 2: moves server-owned AI groups (and groups placed by Zeus) to connected
// headless clients, so the AI's thinking runs in other processes / on other machines.
// Works with 1, 2, 3 or more HCs. When an HC drops, the engine returns its groups to the server
// and the next passes hand them out again among the HCs that are left.
// Skips: player groups, UAV crews, units under Zeus remote control, groups younger than 30 s,
// groups marked A3OPT_noTransfer, A3OPT_noHC or acex_headless_blacklist, missions that manage HCs themselves.
// For the mission:
//   A3OPT_hcState  - public variable, array of [profileName, owner, groupCount, weight], one per HC in game
//                    ([] while no HC is connected); republished whenever it changes.
//   A3OPT_noTransfer - group variable; true = this group never leaves the machine it is on.
//   A3OPT_roleOf   - mission variable (server); if it is code it is called with [group] and returns
//                    the wanted HC profile name ("HC02") or "". The group goes to that HC while it is in game.
if (!isServer) exitWith {};
if (missionNamespace getVariable ["A3OPT_hcStarted", false]) exitWith {};
A3OPT_hcStarted = true;
A3OPT_hcState = [];
publicVariable "A3OPT_hcState";
[] spawn {
    sleep 30;
    if ((toLower missionName) find "antistasi" >= 0) exitWith {
        diag_log "[A3OPT_HC] Antistasi manages headless clients itself - balancer stays off.";
    };
    // HC weights by profile name (-name=HC02), lower case: weight 3 = three times the AI of a weight-1 HC.
    // Written by the launcher from the HC slots; can be changed in a running game by
    // setting A3OPT_hcWeights on the server. Missing names weigh 1.
    if (isNil "A3OPT_hcWeights") then { A3OPT_hcWeights = createHashMapFromArray /*A3OPT_WEIGHTS*/[]; };
    diag_log format ["[A3OPT_HC] balancer started, weights %1", A3OPT_hcWeights];
    // Zeus: AI a curator places belongs to the curator's computer, not the server, so it never reaches an HC.
    // Every client with an interface tags the groups its curator places (A3OPT_zeus); step 1 takes them too.
    // Only tagged groups leave a client: the player's squad and AI the mission creates on clients stay put.
    [[], {
        if (!hasInterface) exitWith {};
        waitUntil {sleep 1; !isNull player};
        while {true} do {
            private _cur = getAssignedCuratorLogic player;
            if (!isNull _cur && {!(_cur getVariable ["A3OPT_zeusEH", false])}) then {
                _cur setVariable ["A3OPT_zeusEH", true];
                _cur addEventHandler ["CuratorGroupPlaced", { (_this select 1) setVariable ["A3OPT_zeus", true, true]; }];
                _cur addEventHandler ["CuratorObjectPlaced", {
                    private _g = group effectiveCommander (_this select 1);
                    if (!isNull _g) then { _g setVariable ["A3OPT_zeus", true, true]; };
                }];
            };
            sleep 10;
        };
    }] remoteExec ["spawn", -2, "A3OPT_zeusTag"];
    // AI that may run on any HC: no players, no UAV crews, not opted out.
    private _movable = {
        params ["_g"];
        private _u = units _g;
        count _u > 0
            && {side _g != sideLogic}
            && {({isPlayer _x} count _u) == 0}
            && {({alive _x} count _u) > 0}
            && {({unitIsUAV vehicle _x} count _u) == 0}
            && {({isPlayer effectiveCommander vehicle _x} count _u) == 0}
            // A unit a curator is driving through Zeus "Remote Control": changing its owner drops the control.
            && {({!isNull (_x getVariable ["bis_fnc_moduleRemoteControl_owner", objNull])} count _u) == 0}
            && {!(_g getVariable ["A3OPT_noTransfer", false])}
            && {!(_g getVariable ["A3OPT_noHC", false])}
            && {!(_g getVariable ["acex_headless_blacklist", false])}
    };
    // The mission's wish for a group: HC profile name in lower case, or "" (no wish, no A3OPT_roleOf, bad answer).
    private _roleOf = {
        params ["_g"];
        private _f = missionNamespace getVariable ["A3OPT_roleOf", 0];
        if !(_f isEqualType {}) exitWith {""};
        private _r = [_g] call _f;
        if (isNil "_r") exitWith {""};
        if !(_r isEqualType "") exitWith {""};
        toLower _r
    };
    private _warned = false;
    private _since = diag_tickTime;
    private _tick = 0;
    private _rushUntil = 0;
    private _lastNames = [];
    private _lastState = [];
    while {true} do {
        sleep 20;
        _tick = _tick + 1;
        // Connected HCs from the user list: a slot entity keeps a stale owner after its HC reconnects.
        private _hcInfo = (allUsers apply {getUserInfo _x}) select {(count _x > 7) && {_x select 7} && {(_x select 1) > 2}};
        private _ids = _hcInfo apply {_x select 1};
        private _names = _hcInfo apply {toLower (_x select 3)};
        private _w = _names apply {(A3OPT_hcWeights getOrDefault [_x, 1]) max 0.1};
        // An HC joined or dropped. After a drop its groups are local to the server again:
        // for the next two minutes step 1 hands out 25 groups per pass instead of 10.
        private _sorted = +_names;
        _sorted sort true;
        if !(_sorted isEqualTo _lastNames) then {
            if ((_lastNames findIf {!(_x in _sorted)}) >= 0) then { _rushUntil = _tick + 6; };
            diag_log format ["[A3OPT_HC] headless clients in game: %1 (before: %2)", _sorted, _lastNames];
            _lastNames = _sorted;
        };
        if (!_warned && {count _ids == 0} && {diag_tickTime - _since > 90}) then {
            _warned = true;
            diag_log "[A3OPT_HC] no headless client in game: the mission needs a playable HeadlessClient_F slot, otherwise HC stays in the lobby.";
        };
        if (_warned && {count _ids > 0}) then {
            _warned = false;
            _since = diag_tickTime;
            diag_log format ["[A3OPT_HC] headless client in game, owners: %1", _ids];
        };
        // Units and groups each HC holds now.
        private _load = _ids apply {0};
        private _groups = _ids apply {0};
        {
            private _i = _ids find (groupOwner _x);
            if (_i >= 0) then {
                private _n = {alive _x} count units _x;
                if (_n > 0) then {
                    _load set [_i, (_load select _i) + _n];
                    _groups set [_i, (_groups select _i) + 1];
                };
            };
        } forEach allGroups;
        if ((count _ids > 0) && {!(missionNamespace getVariable ["ace_headless_enabled", false])}) then {
            private _hasRole = (missionNamespace getVariable ["A3OPT_roleOf", 0]) isEqualType {};
            private _batch = [10, 25] select (_tick < _rushUntil);
            // 1. New server groups and groups placed by Zeus on a client go to the HC the mission named
            // (A3OPT_roleOf) or, without a wish, to the HC whose load per weight stays lowest.
            // A group already on an HC moves only when the mission names another HC that is in game.
            private _moved = 0;
            {
                private _g = _x;
                if (_moved < _batch) then {
                    private _own = groupOwner _g;
                    private _onHc = _own in _ids;
                    private _take = local _g || {(_g getVariable ["A3OPT_zeus", false]) && {!_onHc}};
                    if ((_take || {_onHc && {_hasRole}}) && {[_g] call _movable}) then {
                        private _want = -1;
                        if (_hasRole) then {
                            private _r = [_g] call _roleOf;
                            if (_r != "") then { _want = _names find _r; };
                        };
                        private _go = false;
                        if (_take) then {
                            private _seen = _g getVariable ["A3OPT_seen", -1];
                            if (_seen < 0) then {
                                _g setVariable ["A3OPT_seen", time];
                            } else {
                                _go = (time - _seen > 30);
                            };
                        } else {
                            _go = (_want >= 0)
                                && {(_ids select _want) != _own}
                                && {behaviour leader _g != "COMBAT"}
                                && {time - (_g getVariable ["A3OPT_movedAt", -1000]) > 120};
                        };
                        if (_go) then {
                            private _n = {alive _x} count units _g;
                            private _i = _want;
                            if (_i < 0) then {
                                private _score = _load apply {0};
                                { _score set [_forEachIndex, (_x + _n) / (_w select _forEachIndex)] } forEach _load;
                                _i = _score find (selectMin _score);
                            };
                            if (_g setGroupOwner (_ids select _i)) then {
                                private _old = _ids find _own;
                                if (_old >= 0) then {
                                    _load set [_old, ((_load select _old) - _n) max 0];
                                    _groups set [_old, ((_groups select _old) - 1) max 0];
                                };
                                _load set [_i, (_load select _i) + _n];
                                _groups set [_i, (_groups select _i) + 1];
                                _g setVariable ["A3OPT_movedAt", time];
                                _moved = _moved + 1;
                            };
                        };
                    };
                };
            } forEach allGroups;
            if (_moved > 0) then {
                diag_log format ["[A3OPT_HC] moved %1 groups to HC; units per HC: %2", _moved, _load];
            };
            // 2. Once a minute: groups already on an HC are not reassigned by step 1, so after an HC
            // restarts everything stays on the others. Shift up to 4 groups out of combat (10 into an
            // HC that is almost empty) from the HC furthest above its weighted share to the one furthest below.
            // Groups the mission pinned to an HC that is in game stay where they are.
            if ((_tick % 3 == 0) && {count _ids > 1}) then {
                private _total = 0; { _total = _total + _x } forEach _load;
                private _sumW = 0; { _sumW = _sumW + _x } forEach _w;
                private _over = _load apply {0};
                { _over set [_forEachIndex, _x - _total * (_w select _forEachIndex) / _sumW] } forEach _load;
                private _from = _over find (selectMax _over);
                private _to = _over find (selectMin _over);
                private _excess = (_over select _from) min (-(_over select _to));
                if (_from != _to && {_excess > (8 max (_total * 0.05))}) then {
                    // An HC that has just (re)connected holds under a quarter of its share: fill it faster.
                    private _share = _total * (_w select _to) / _sumW;
                    private _limit = [4, 10] select ((_load select _to) < _share / 4);
                    private _shifted = 0; private _units = 0;
                    {
                        private _g = _x;
                        private _n = {alive _x} count units _g;
                        if ((_shifted < _limit)
                            && {groupOwner _g == (_ids select _from)}
                            && {_units + _n <= _excess + 4}
                            && {behaviour leader _g != "COMBAT"}
                            && {time - (_g getVariable ["A3OPT_movedAt", -1000]) > 300}
                            && {[_g] call _movable}
                            && {!_hasRole || {(_names find ([_g] call _roleOf)) < 0}}
                        ) then {
                            if (_g setGroupOwner (_ids select _to)) then {
                                _g setVariable ["A3OPT_movedAt", time];
                                _shifted = _shifted + 1;
                                _units = _units + _n;
                                _load set [_from, ((_load select _from) - _n) max 0];
                                _groups set [_from, ((_groups select _from) - 1) max 0];
                                _load set [_to, (_load select _to) + _n];
                                _groups set [_to, (_groups select _to) + 1];
                            };
                        };
                    } forEach allGroups;
                    if (_shifted > 0) then {
                        diag_log format ["[A3OPT_HC] rebalanced %1 groups (%2 units) %3 -> %4; units per HC: %5, weights %6",
                            _shifted, _units, (_hcInfo select _from) select 3, (_hcInfo select _to) select 3, _load, _w];
                    };
                };
            };
        };
        // Summary for the mission: [profileName, owner, groupCount, weight] per HC; sent only when it changed.
        private _state = [];
        { _state pushBack [(_hcInfo select _forEachIndex) select 3, _x, _groups select _forEachIndex, _w select _forEachIndex]; } forEach _ids;
        if !(_state isEqualTo _lastState) then {
            _lastState = +_state;
            A3OPT_hcState = _state;
            publicVariable "A3OPT_hcState";
        };
    };
};
"#;

/// Скрипт балансира с вшитыми весами (литерал массива SQF). Имена — в нижнем регистре.
pub fn balancer_sqf(weights: &[(String, f64)]) -> String {
    let list = weights
        .iter()
        .filter(|(n, w)| !n.is_empty() && n.chars().all(|c| c.is_ascii_alphanumeric() || c == '_') && w.is_finite() && *w > 0.0)
        .map(|(n, w)| format!("[\"{}\", {}]", n.to_lowercase(), w))
        .collect::<Vec<_>>()
        .join(", ");
    FN_INIT_SQF.replace("/*A3OPT_WEIGHTS*/[]", &format!("[{}]", list))
}

/// Пишет @A3Opt_HC\addons\a3opt_hc.pbo в папку `root`; возвращает папку мода.
pub fn write_balancer(root: &Path, weights: &[(String, f64)]) -> std::io::Result<std::path::PathBuf> {
    let modd = root.join("@A3Opt_HC");
    let sqf = balancer_sqf(weights);
    write_pbo(&modd.join("addons").join("a3opt_hc.pbo"), ADDON_PREFIX, &[("config.cpp", CONFIG_CPP.as_bytes()), ("fn_init.sqf", sqf.as_bytes())])?;
    std::fs::write(modd.join("mod.cpp"), "name = \"A3 Optimizer 2 HC balancer\";\nauthor = \"A3 Optimizer\";\n")?;
    Ok(modd)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn balanced(sqf: &str) {
        for (o, c) in [('[', ']'), ('{', '}'), ('(', ')')] {
            assert_eq!(sqf.matches(o).count(), sqf.matches(c).count(), "{}{}", o, c);
        }
        assert_eq!(sqf.matches('"').count() % 2, 0, "кавычки парные");
    }

    #[test]
    fn weights_from_slots_are_baked_into_the_script() {
        let w = crate::hc::weights(&crate::hc::default_slots());
        let sqf = balancer_sqf(&w);
        assert!(sqf.contains("A3OPT_hcWeights = createHashMapFromArray [[\"hc01\", 1], [\"hc02\", 6]];"), "{}", sqf);
        assert!(!sqf.contains("/*A3OPT_WEIGHTS*/"));
        // Три HC и «грязные» записи: недопустимые имена и веса не попадают в скрипт.
        let sqf = balancer_sqf(&[("HC01".into(), 1.0), ("hc02".into(), 6.0), ("hc03".into(), 3.0), ("x\"]; hint 1; [\"".into(), 2.0), ("hc04".into(), -1.0), ("hc05".into(), f64::NAN)]);
        assert!(sqf.contains("createHashMapFromArray [[\"hc01\", 1], [\"hc02\", 6], [\"hc03\", 3]];"), "{}", sqf);
        balanced(&sqf);
        // Без слотов все HC равны.
        assert!(balancer_sqf(&[]).contains("A3OPT_hcWeights = createHashMapFromArray [];"));
    }

    #[test]
    fn zeus_groups_and_old_exceptions_are_kept() {
        let sqf = balancer_sqf(&[]);
        // Метки Zeus ставятся на каждом клиенте с интерфейсом, в том числе у вошедших позже (JIP).
        assert!(sqf.contains("remoteExec [\"spawn\", -2, \"A3OPT_zeusTag\"]"));
        assert!(sqf.contains("\"CuratorGroupPlaced\"") && sqf.contains("\"CuratorObjectPlaced\""));
        assert!(sqf.contains("setVariable [\"A3OPT_zeus\", true, true]"));
        // Шаг 1 берёт помеченные группы, которые ещё не на HC.
        assert!(sqf.contains("private _take = local _g || {(_g getVariable [\"A3OPT_zeus\", false]) && {!_onHc}};"));
        // Юниты под управлением Zeus не меняют владельца; вернувшийся HC наполняется быстрее.
        assert!(sqf.contains("bis_fnc_moduleRemoteControl_owner"));
        assert!(sqf.contains("private _limit = [4, 10] select ((_load select _to) < _share / 4);"));
        // Antistasi, ACE headless и прежние метки-исключения.
        assert!(sqf.contains("find \"antistasi\" >= 0) exitWith"));
        assert!(sqf.contains("ace_headless_enabled"));
        assert!(sqf.contains("\"A3OPT_noHC\"") && sqf.contains("\"acex_headless_blacklist\""));
        assert!(sqf.contains("unitIsUAV") && sqf.contains("isPlayer"));
        balanced(&sqf);
    }

    #[test]
    fn mission_hooks_state_no_transfer_and_role() {
        let sqf = balancer_sqf(&[]);
        // Сводка: объявлена сразу, публикуется при изменении, формат [имя, owner, числоГрупп, вес].
        assert_eq!(STATE_VAR, "A3OPT_hcState");
        assert!(sqf.contains("A3OPT_hcState = [];\npublicVariable \"A3OPT_hcState\";"));
        assert!(sqf.contains("_state pushBack [(_hcInfo select _forEachIndex) select 3, _x, _groups select _forEachIndex, _w select _forEachIndex];"));
        assert!(sqf.contains("if !(_state isEqualTo _lastState) then"));
        assert_eq!(sqf.matches("publicVariable \"A3OPT_hcState\"").count(), 2);
        // Флаг группы.
        assert!(sqf.contains("&& {!(_g getVariable [\"A3OPT_noTransfer\", false])}"));
        // Роль от миссии: вызывается, только если это код; ответ не-строка = «нет пожелания».
        assert!(sqf.contains("private _f = missionNamespace getVariable [\"A3OPT_roleOf\", 0];"));
        assert!(sqf.contains("if !(_f isEqualType {}) exitWith {\"\"};"));
        assert!(sqf.contains("if !(_r isEqualType \"\") exitWith {\"\"};"));
        assert!(sqf.contains("if (_r != \"\") then { _want = _names find _r; };"));
        // Закреплённые за живым HC группы не перекладываются выравниванием.
        assert!(sqf.contains("&& {!_hasRole || {(_names find ([_g] call _roleOf)) < 0}}"));
        // Отвал HC: ускоренная раздача вернувшихся серверу групп.
        assert!(sqf.contains("_rushUntil = _tick + 6;") && sqf.contains("private _batch = [10, 25] select (_tick < _rushUntil);"));
        // Состояние считается и публикуется и без HC (пустой массив), и при включённом ACE headless.
        let loop_at = sqf.find("while {true} do {\n        sleep 20;").unwrap();
        let active_at = sqf.find("if ((count _ids > 0) && {!(missionNamespace getVariable [\"ace_headless_enabled\", false])}) then {").unwrap();
        let state_at = sqf.find("private _state = [];").unwrap();
        assert!(loop_at < active_at && active_at < state_at);
    }

    #[test]
    fn addon_is_written_and_read_back() {
        let out = std::env::temp_dir().join(format!("a3opt2-balancer-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&out);
        let modd = write_balancer(&out, &[("hc01".into(), 1.0), ("hc02".into(), 6.0), ("hc03".into(), 3.0)]).unwrap();
        let pbo = modd.join("addons").join("a3opt_hc.pbo");
        assert_eq!(verify_pbo(&pbo).unwrap(), vec!["config.cpp", "fn_init.sqf"]);
        let p = crate::pbo_read::Pbo::open(&pbo).unwrap();
        assert_eq!(p.prefix(), Some(ADDON_PREFIX));
        let sqf = String::from_utf8(p.read_file("fn_init.sqf").unwrap().unwrap()).unwrap();
        assert!(sqf.contains("[\"hc03\", 3]"));
        assert_eq!(p.read_file("config.cpp").unwrap().unwrap(), CONFIG_CPP.as_bytes());
        assert!(modd.join("mod.cpp").exists());
        // Испорченный файл не проходит проверку.
        let mut b = std::fs::read(&pbo).unwrap();
        let n = b.len();
        b[n / 2] ^= 1;
        std::fs::write(&pbo, b).unwrap();
        assert!(verify_pbo(&pbo).is_err());
        let _ = std::fs::remove_dir_all(&out);
    }
}
