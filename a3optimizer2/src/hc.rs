// Слоты headless-клиентов: локальные (запускает лаунчер на этом ПК) и удалённые (другая машина
// подключается сама). Из слотов строятся белые списки server.cfg, веса балансира и раскладка ядер.
use serde::{Deserialize, Serialize};

pub const MAX_SLOTS: usize = 4;

#[derive(Serialize, Deserialize, Clone, Copy, Debug, PartialEq)]
#[serde(rename_all = "snake_case")]
pub enum Kind {
    Local,
    Remote,
}

#[derive(Serialize, Deserialize, Clone, Copy, Debug, PartialEq)]
#[serde(rename_all = "snake_case")]
pub enum ExeKind {
    /// arma3server_x64.exe -client: без окна и видеокарты, Steam не считает, что запущена игра.
    Server,
    /// arma3_x64.exe -client: как HC01 в прежних запусках.
    Game,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(default)]
pub struct Slot {
    pub enabled: bool,
    /// Имя профиля HC (-name=). По нему балансир берёт вес, оно же в A3OPT_hcState.
    pub name: String,
    pub kind: Kind,
    /// IPv4 удалённой машины; для локального слота не используется.
    pub ip: String,
    /// Доля ИИ относительно других HC, 1–10.
    pub weight: u32,
    pub exe: ExeKind,
    /// -limitFPS для HC; 0 — ключ не задаётся.
    pub limit_fps: u32,
    pub note: String,
}

impl Default for Slot {
    fn default() -> Self {
        Slot { enabled: false, name: String::new(), kind: Kind::Local, ip: String::new(), weight: 1, exe: ExeKind::Game, limit_fps: 0, note: String::new() }
    }
}

/// План владельца: HC01 на этом ПК, HC02 — ноутбук, HC03 — второй ПК (появится позже), HC04 — запас.
pub fn default_slots() -> Vec<Slot> {
    vec![
        Slot { enabled: true, name: "HC01".into(), kind: Kind::Local, ip: String::new(), weight: 1, exe: ExeKind::Game, limit_fps: 0, note: "этот ПК".into() },
        Slot { enabled: true, name: "HC02".into(), kind: Kind::Remote, ip: "192.168.1.85".into(), weight: 6, exe: ExeKind::Server, limit_fps: 100, note: "ноутбук".into() },
        Slot { enabled: false, name: "HC03".into(), kind: Kind::Remote, ip: String::new(), weight: 3, exe: ExeKind::Server, limit_fps: 100, note: "второй ПК i7-7700K".into() },
        Slot { enabled: false, name: "HC04".into(), kind: Kind::Local, ip: String::new(), weight: 1, exe: ExeKind::Game, limit_fps: 0, note: String::new() },
    ]
}

pub fn default_name(i: usize) -> String {
    format!("HC{:02}", i + 1)
}

pub fn valid_name(n: &str) -> bool {
    !n.is_empty() && n.len() <= 16 && n.chars().all(|c| c.is_ascii_alphanumeric() || c == '_')
}

pub fn valid_ip(ip: &str) -> bool {
    ip.trim().parse::<std::net::Ipv4Addr>().is_ok()
}

/// Приводит слоты к рабочему виду: ровно MAX_SLOTS штук, имена допустимые и разные, вес 1–10,
/// лимит FPS 0 или 20–1000. Вызывается после чтения settings.json и перед запуском.
pub fn normalize(slots: &mut Vec<Slot>) {
    slots.truncate(MAX_SLOTS);
    let defaults = default_slots();
    while slots.len() < MAX_SLOTS {
        slots.push(defaults[slots.len()].clone());
    }
    for i in 0..slots.len() {
        let name = slots[i].name.trim().to_string();
        let taken = slots[..i].iter().any(|s| s.name.eq_ignore_ascii_case(&name));
        slots[i].name = if valid_name(&name) && !taken {
            name
        } else {
            // Свободное имя вида HCnn.
            (i..i + 100).map(default_name).find(|n| !slots.iter().enumerate().any(|(k, s)| k != i && s.name.eq_ignore_ascii_case(n))).unwrap_or_else(|| default_name(i))
        };
        let s = &mut slots[i];
        s.weight = s.weight.clamp(1, 10);
        if s.limit_fps != 0 {
            s.limit_fps = s.limit_fps.clamp(20, 1000);
        }
        s.ip = s.ip.trim().to_string();
    }
}

/// Включённые локальные слоты — их запускает лаунчер.
pub fn local(slots: &[Slot]) -> Vec<&Slot> {
    slots.iter().filter(|s| s.enabled && s.kind == Kind::Local).collect()
}

/// Включённые удалённые слоты с правильным IPv4 — их сервер ждёт с других машин.
pub fn remote(slots: &[Slot]) -> Vec<&Slot> {
    slots.iter().filter(|s| s.enabled && s.kind == Kind::Remote && valid_ip(&s.ip)).collect()
}

/// Адреса для headlessClients[]: 127.0.0.1 (локальные HC) и удалённые машины, без повторов.
pub fn whitelist(slots: &[Slot]) -> Vec<String> {
    let mut v = vec!["127.0.0.1".to_string()];
    for s in remote(slots) {
        let ip = s.ip.trim().to_string();
        if !v.contains(&ip) {
            v.push(ip);
        }
    }
    v
}

/// Веса для балансира: (имя в нижнем регистре, вес) по всем работающим слотам.
pub fn weights(slots: &[Slot]) -> Vec<(String, f64)> {
    local(slots).into_iter().chain(remote(slots)).map(|s| (s.name.to_lowercase(), s.weight as f64)).collect()
}

/// Доля ИИ слота в процентах среди работающих слотов.
pub fn share(slots: &[Slot], name: &str) -> f64 {
    let w = weights(slots);
    let total: f64 = w.iter().map(|(_, x)| x).sum();
    w.iter().find(|(n, _)| n.eq_ignore_ascii_case(name)).map(|(_, x)| 100.0 * x / total.max(1.0)).unwrap_or(0.0)
}

/// Что мешает слотам работать — строки для интерфейса и журнала.
pub fn problems(slots: &[Slot]) -> Vec<String> {
    let mut v = Vec::new();
    for s in slots.iter().filter(|s| s.enabled && s.kind == Kind::Remote) {
        if s.ip.trim().is_empty() {
            v.push(format!("{}: удалённый слот включён, но IPv4 не задан — сервер его не пустит", s.name));
        } else if !valid_ip(&s.ip) {
            v.push(format!("{}: «{}» — не IPv4-адрес", s.name, s.ip));
        }
    }
    let r = remote(slots);
    for (i, a) in r.iter().enumerate() {
        if r[..i].iter().any(|b| b.ip.trim() == a.ip.trim()) {
            v.push(format!("{}: адрес {} уже занят другим слотом (два HC с одной машины — допустимо, но проверьте)", a.name, a.ip));
        }
    }
    if local(slots).is_empty() && r.is_empty() {
        v.push("ни одного рабочего HC: весь ИИ останется на сервере".into());
    }
    v
}

/// Маски ядер: (игра, сервер, локальные HC). Ядро = 2 потока (SMT), маска ядра c = 0b11 << (2*c).
/// Правило: каждый локальный HC получает своё физическое ядро с конца списка; игра и сервер
/// делят оставшиеся R ядер и не заходят на ядра HC, пока ядер хватает.
///   R >= 5: сервер — два своих ядра, игра — остальные;
///   R == 4: игра — три ядра, сервер — одно своё ядро + последнее ядро игры (общее с игрой, не с HC):
///           на одном ядре сервер держал 31–32 FPS уже при 40 бойцах, второе нужно его рабочим потокам;
///   R == 3: игра — два ядра, сервер — одно;   R == 2: игра — одно, сервер — одно.
/// Ryzen 5 5600X (6 ядер / 12 потоков):
///   0 HC: игра ядра 0–3 (0FF), сервер 4–5 (F00);
///   1 HC: игра 0–2 (03F), сервер 3–4 (3C0), HC ядро 5 (C00);
///   2 HC: игра 0–2 (03F), сервер 2–3 (0F0, ядро 2 общее с игрой), HC ядра 4 (300) и 5 (C00);
///   3 HC: игра 0–1 (00F), сервер 2 (030), HC ядра 3 (0C0), 4 (300), 5 (C00) — тесно, третий HC лучше
///         держать на другой машине;
///   4 HC: игра ядро 0 (003), сервер ядро 1 (00C), HC ядра 2–5 — только для проверки, играть так нельзя.
/// Если HC больше, чем ядер без двух, лишние HC делят ядра HC между собой.
/// Меньше четырёх ядер — всем всё. Раскладка расчётная, проверяется сравнением FPS в игре.
pub fn masks(threads: u32, hcs: u32) -> (u64, u64, Vec<u64>) {
    let threads = threads.min(64);
    let cores = (threads / 2).max(1);
    let core = |c: u32| 0b11u64 << (c * 2);
    let range = |from: u32, to: u32| (from..to).fold(0u64, |m, c| m | core(c));
    let all = if threads >= 64 { u64::MAX } else { (1u64 << threads) - 1 };
    if cores < 4 {
        return (all, all, vec![all; hcs as usize]);
    }
    let hc_cores = hcs.min(cores - 2);
    let r = cores - hc_cores;
    let (client, server) = match r {
        2 => (core(0), core(1)),
        3 => (range(0, 2), core(2)),
        4 => (range(0, 3), range(2, 4)),
        _ => (range(0, r - 2), range(r - 2, r)),
    };
    let hc = (0..hcs).map(|i| core(r + i % hc_cores.max(1))).collect();
    (client, server, hc)
}

#[derive(Clone, Debug, PartialEq)]
pub struct Layout {
    pub game: u64,
    pub server: u64,
    /// (имя слота, маска) для каждого включённого локального HC, в порядке слотов.
    pub hc: Vec<(String, u64)>,
}

/// Раскладка ядер по слотам; split = false — всем все ядра (маска !0).
pub fn layout(threads: u32, slots: &[Slot], split: bool) -> Layout {
    let loc = local(slots);
    if !split {
        return Layout { game: !0, server: !0, hc: loc.iter().map(|s| (s.name.clone(), !0u64)).collect() };
    }
    let (game, server, hc) = masks(threads, loc.len() as u32);
    Layout { game, server, hc: loc.iter().zip(hc).map(|(s, m)| (s.name.clone(), m)).collect() }
}

/// Номера физических ядер маски: «0–2», «5», «все».
pub fn cores_text(mask: u64, threads: u32) -> String {
    if mask == !0u64 {
        return "все".into();
    }
    let cores: Vec<u32> = (0..(threads.min(64) / 2).max(1)).filter(|c| mask & (0b11u64 << (c * 2)) != 0).collect();
    let mut parts: Vec<String> = Vec::new();
    let mut i = 0;
    while i < cores.len() {
        let mut j = i;
        while j + 1 < cores.len() && cores[j + 1] == cores[j] + 1 {
            j += 1;
        }
        parts.push(if j > i { format!("{}–{}", cores[i], cores[j]) } else { cores[i].to_string() });
        i = j + 1;
    }
    parts.join(",")
}

#[cfg(test)]
mod tests {
    use super::*;

    fn slot(name: &str, kind: Kind, ip: &str, weight: u32, enabled: bool) -> Slot {
        Slot { enabled, name: name.into(), kind, ip: ip.into(), weight, ..Default::default() }
    }

    #[test]
    fn defaults_follow_the_owners_plan() {
        let s = default_slots();
        assert_eq!(s.len(), MAX_SLOTS);
        assert_eq!((s[0].name.as_str(), s[0].kind, s[0].weight, s[0].enabled), ("HC01", Kind::Local, 1, true));
        assert_eq!((s[1].name.as_str(), s[1].kind, s[1].ip.as_str(), s[1].weight, s[1].enabled), ("HC02", Kind::Remote, "192.168.1.85", 6, true));
        assert_eq!((s[2].name.as_str(), s[2].kind, s[2].ip.as_str(), s[2].weight, s[2].enabled), ("HC03", Kind::Remote, "", 3, false));
        assert_eq!(whitelist(&s), vec!["127.0.0.1", "192.168.1.85"]);
        assert_eq!(weights(&s), vec![("hc01".to_string(), 1.0), ("hc02".to_string(), 6.0)]);
        assert!((share(&s, "HC02") - 600.0 / 7.0).abs() < 1e-9);
        assert!(problems(&s).is_empty());
    }

    #[test]
    fn six_core_layout_for_one_two_three_local_hcs() {
        // Ryzen 5 5600X: 12 потоков.
        assert_eq!(masks(12, 0), (0x0FF, 0xF00, vec![]));
        assert_eq!(masks(12, 1), (0x03F, 0x3C0, vec![0xC00]));
        assert_eq!(masks(12, 2), (0x03F, 0x0F0, vec![0x300, 0xC00]));
        assert_eq!(masks(12, 3), (0x00F, 0x030, vec![0x0C0, 0x300, 0xC00]));
        assert_eq!(masks(12, 4), (0x003, 0x00C, vec![0x030, 0x0C0, 0x300, 0xC00]));
        for n in 0..=4u32 {
            let (game, server, hc) = masks(12, n);
            assert_eq!(hc.len(), n as usize);
            for (i, m) in hc.iter().enumerate() {
                assert_eq!(m.count_ones(), 2, "HC {} = одно физическое ядро", i + 1);
                assert_eq!(m & (game | server), 0, "HC {} делит ядро с игрой или сервером", i + 1);
                assert!(hc.iter().skip(i + 1).all(|o| o & m == 0), "два HC на одном ядре");
            }
            assert_eq!(game | server | hc.iter().fold(0, |a, b| a | b), 0xFFF, "все потоки заняты");
            assert!(game != 0 && server != 0);
        }
    }

    #[test]
    fn other_cpus_get_a_layout_too() {
        // 4 ядра / 8 потоков и 3 HC: ядер HC два, третий HC делит ядро с первым.
        assert_eq!(masks(8, 3), (0x03, 0x0C, vec![0x30, 0xC0, 0x30]));
        // Меньше четырёх ядер: всем всё.
        assert_eq!(masks(4, 2), (0xF, 0xF, vec![0xF, 0xF]));
        // 8 ядер / 16 потоков, 3 HC: сервер два своих ядра.
        assert_eq!(masks(16, 3), (0x003F, 0x03C0, vec![0x0C00, 0x3000, 0xC000]));
        // 64 потока не переполняют маску.
        let (g, s, h) = masks(64, 2);
        assert_eq!(g | s | h[0] | h[1], u64::MAX);
    }

    #[test]
    fn layout_follows_enabled_local_slots() {
        let mut s = default_slots();
        let l = layout(12, &s, true);
        assert_eq!(l, Layout { game: 0x03F, server: 0x3C0, hc: vec![("HC01".into(), 0xC00)] });
        // Три локальных HC: слот 2 становится локальным, слот 4 включается.
        s[1].kind = Kind::Local;
        s[3].enabled = true;
        let l = layout(12, &s, true);
        assert_eq!((l.game, l.server), (0x00F, 0x030));
        assert_eq!(l.hc, vec![("HC01".to_string(), 0x0C0), ("HC02".to_string(), 0x300), ("HC04".to_string(), 0xC00)]);
        // Только удалённые: игре и серверу весь процессор.
        s[0].enabled = false;
        s[1].kind = Kind::Remote;
        s[3].enabled = false;
        assert_eq!(layout(12, &s, true), Layout { game: 0x0FF, server: 0xF00, hc: vec![] });
        // Без разделения ядер — все маски «все».
        s[0].enabled = true;
        assert_eq!(layout(12, &s, false), Layout { game: !0, server: !0, hc: vec![("HC01".into(), !0)] });
        assert_eq!(cores_text(0x03F, 12), "0–2");
        assert_eq!(cores_text(0xC00, 12), "5");
        assert_eq!(cores_text(0xF0F, 12), "0–1,4–5");
        assert_eq!(cores_text(!0, 12), "все");
    }

    #[test]
    fn whitelist_and_weights_skip_disabled_and_broken_slots() {
        let s = vec![
            slot("HC01", Kind::Local, "", 1, true),
            slot("HC02", Kind::Remote, "192.168.1.85", 6, true),
            slot("HC03", Kind::Remote, " 192.168.1.90 ", 3, true),
            slot("HC04", Kind::Remote, "192.168.1.85", 2, false),
        ];
        assert_eq!(whitelist(&s), vec!["127.0.0.1", "192.168.1.85", "192.168.1.90"]);
        assert_eq!(weights(&s).iter().map(|(n, w)| (n.as_str(), *w)).collect::<Vec<_>>(), vec![("hc01", 1.0), ("hc02", 6.0), ("hc03", 3.0)]);
        let bad = vec![slot("HC01", Kind::Remote, "", 1, true), slot("HC02", Kind::Remote, "ноутбук", 1, true), slot("HC03", Kind::Remote, "300.1.1.1", 1, true)];
        assert_eq!(whitelist(&bad), vec!["127.0.0.1"]);
        assert!(weights(&bad).is_empty());
        let p = problems(&bad);
        assert_eq!(p.len(), 4, "{:?}", p);
        // Один адрес в двух слотах попадает в список один раз.
        let twice = vec![slot("A", Kind::Remote, "10.0.0.7", 1, true), slot("B", Kind::Remote, "10.0.0.7", 1, true)];
        assert_eq!(whitelist(&twice), vec!["127.0.0.1", "10.0.0.7"]);
        assert_eq!(problems(&twice).len(), 1);
    }

    #[test]
    fn normalize_repairs_names_weights_and_count() {
        let mut s = vec![slot("HC02", Kind::Local, "", 0, true), slot("hc02", Kind::Remote, " 10.0.0.1 ", 99, true), slot("плохое имя", Kind::Local, "", 5, false)];
        s[0].limit_fps = 5;
        s[1].limit_fps = 5000;
        normalize(&mut s);
        assert_eq!(s.len(), MAX_SLOTS);
        assert_eq!(s[0].name, "HC02");
        assert_eq!(s[1].name, "HC03", "повтор имени заменён свободным");
        assert_eq!(s[2].name, "HC05", "недопустимое имя заменено свободным (HC04 занят четвёртым слотом)");
        assert!(valid_name(&s[3].name));
        let mut names: Vec<String> = s.iter().map(|x| x.name.to_lowercase()).collect();
        names.sort();
        names.dedup();
        assert_eq!(names.len(), MAX_SLOTS, "имена разные");
        assert_eq!((s[0].weight, s[1].weight), (1, 10));
        assert_eq!((s[0].limit_fps, s[1].limit_fps, s[2].limit_fps), (20, 1000, 0));
        assert_eq!(s[1].ip, "10.0.0.1");
        let mut many = vec![Slot::default(); 9];
        normalize(&mut many);
        assert_eq!(many.len(), MAX_SLOTS);
        assert_eq!(many.iter().map(|x| x.name.as_str()).collect::<Vec<_>>(), vec!["HC01", "HC02", "HC03", "HC04"]);
    }
}
