// Параметры локального сервера: server.cfg, basic.cfg (сеть), ключи запуска сервера и HC,
// сложность Custom в профиле сервера. Всё пишется в папку out приложения, файлы игры не трогаются.
use crate::hc::{self, Slot};
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(default)]
pub struct BasicCfg {
    /// Писать basic.cfg и передавать его серверу ключом -cfg. Выключено — сеть на умолчаниях движка.
    pub enabled: bool,
    pub max_msg_send: u32,
    pub max_size_guaranteed: u32,
    pub max_size_nonguaranteed: u32,
    pub min_bandwidth: u64,
    pub max_bandwidth: u64,
    pub min_error_to_send: f64,
    pub min_error_to_send_near: f64,
    pub max_custom_file_size: u32,
    pub max_packet_size: u32,
}

impl BasicCfg {
    /// «LAN (быстро)»: все машины в одной проводной/домашней сети.
    pub fn lan() -> BasicCfg {
        BasicCfg {
            enabled: true,
            max_msg_send: 1024,
            max_size_guaranteed: 512,
            max_size_nonguaranteed: 256,
            min_bandwidth: 5_000_000,
            max_bandwidth: 1_000_000_000,
            min_error_to_send: 0.001,
            min_error_to_send_near: 0.01,
            max_custom_file_size: 160_000,
            max_packet_size: 1400,
        }
    }
    /// «Интернет/Tailscale (осторожно)»: канал уже и с потерями, пакет меньше из-за туннеля (MTU 1280).
    pub fn internet() -> BasicCfg {
        BasicCfg {
            enabled: true,
            max_msg_send: 256,
            max_size_guaranteed: 512,
            max_size_nonguaranteed: 256,
            min_bandwidth: 131_072,
            max_bandwidth: 20_000_000,
            min_error_to_send: 0.002,
            min_error_to_send_near: 0.02,
            max_custom_file_size: 160_000,
            max_packet_size: 1200,
        }
    }
    /// Сравнение с пресетом без учёта галочки «писать файл».
    pub fn same_values(&self, o: &BasicCfg) -> bool {
        BasicCfg { enabled: o.enabled, ..self.clone() } == *o
    }
}

impl Default for BasicCfg {
    fn default() -> Self {
        BasicCfg::lan()
    }
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(default)]
pub struct LaunchKeys {
    /// -limitFPS, 0 — без ключа (у сервера тогда потолок 50). Для HC берётся из слота.
    pub limit_fps: u32,
    /// -maxMem в МБ, 0 — без ключа.
    pub max_mem: u32,
    /// -malloc: пусто — как решит игра; system; tbb4malloc_bi; jemalloc_bi …
    pub malloc: String,
    /// -cpuCount, 0 — без ключа.
    pub cpu_count: u32,
    /// -exThreads 0–7, -1 — без ключа.
    pub ex_threads: i32,
    pub enable_ht: bool,
    pub huge_pages: bool,
    /// Только сервер.
    pub load_mission_to_memory: bool,
    /// Только сервер.
    pub auto_init: bool,
    /// Принудительно. Без галочки ключ ставится сам, когда в пресете есть мост разработки.
    pub file_patching: bool,
}

impl Default for LaunchKeys {
    fn default() -> Self {
        LaunchKeys { limit_fps: 0, max_mem: 0, malloc: String::new(), cpu_count: 0, ex_threads: -1, enable_ht: true, huge_pages: true, load_mission_to_memory: true, auto_init: true, file_patching: false }
    }
}

impl LaunchKeys {
    /// Общие для сервера и HC ключи производительности (без limitFPS, autoInit, filePatching).
    pub fn common_args(&self) -> Vec<String> {
        let mut v = Vec::new();
        if self.enable_ht {
            v.push("-enableHT".to_string());
        }
        if self.huge_pages {
            v.push("-hugePages".to_string());
        }
        if self.max_mem > 0 {
            v.push(format!("-maxMem={}", self.max_mem));
        }
        let m = self.malloc.trim();
        if !m.is_empty() && m.chars().all(|c| c.is_ascii_alphanumeric() || c == '_') {
            v.push(format!("-malloc={}", m));
        }
        if self.cpu_count > 0 {
            v.push(format!("-cpuCount={}", self.cpu_count));
        }
        if (0..=7).contains(&self.ex_threads) {
            v.push(format!("-exThreads={}", self.ex_threads));
        }
        v
    }
}

pub struct FlagDef {
    pub key: &'static str,
    pub label: &'static str,
    pub default: u32,
    /// Подписи значений 0, 1, 2…
    pub names: &'static [&'static str],
    pub hint: &'static str,
}

const OFF_ON: &[&str] = &["выкл", "вкл"];
const NEVER_LIMITED_ALWAYS: &[&str] = &["никогда", "вблизи", "всегда"];
const NEVER_FADE_ALWAYS: &[&str] = &["никогда", "гаснут", "всегда"];

/// Флаги class Options сложности Custom. Значения по умолчанию близки к «Regular».
pub const FLAGS: &[FlagDef] = &[
    FlagDef { key: "reducedDamage", label: "Сниженный урон", default: 0, names: OFF_ON, hint: "Игроки получают меньше урона. Включать для расслабленной игры." },
    FlagDef { key: "groupIndicators", label: "Метки своей группы", default: 1, names: NEVER_LIMITED_ALWAYS, hint: "Значки бойцов отряда в 3D. Выкл — для хардкора." },
    FlagDef { key: "friendlyTags", label: "Подписи своих", default: 1, names: NEVER_LIMITED_ALWAYS, hint: "Имена союзников при наведении. Помогает не стрелять по своим." },
    FlagDef { key: "enemyTags", label: "Подписи врагов", default: 0, names: NEVER_LIMITED_ALWAYS, hint: "Имена врагов при наведении. Почти чит, обычно выкл." },
    FlagDef { key: "detectedMines", label: "Обнаруженные мины", default: 1, names: NEVER_LIMITED_ALWAYS, hint: "Треугольники над найденными минами." },
    FlagDef { key: "commands", label: "Значки приказов", default: 1, names: NEVER_FADE_ALWAYS, hint: "3D-значки приказов командира отряда." },
    FlagDef { key: "waypoints", label: "Маркеры точек маршрута", default: 1, names: NEVER_FADE_ALWAYS, hint: "3D-маркер текущей точки/задачи." },
    FlagDef { key: "tacticalPing", label: "Тактический пинг", default: 1, names: &["выкл", "в 3D", "на карте", "3D и карта"], hint: "Метка «смотри сюда» для отряда." },
    FlagDef { key: "weaponInfo", label: "Сведения об оружии", default: 2, names: NEVER_FADE_ALWAYS, hint: "Панель патронов и режима огня." },
    FlagDef { key: "stanceIndicator", label: "Индикатор стойки", default: 2, names: NEVER_FADE_ALWAYS, hint: "Значок стойки бойца." },
    FlagDef { key: "staminaBar", label: "Полоса выносливости", default: 1, names: OFF_ON, hint: "Показывать запас сил." },
    FlagDef { key: "weaponCrosshair", label: "Прицел-перекрестие", default: 1, names: OFF_ON, hint: "Перекрестие от бедра. Выкл — стрельба только через прицел." },
    FlagDef { key: "visionAid", label: "Подсветка целей", default: 0, names: OFF_ON, hint: "Подсвечивает замеченных на периферии. Почти чит." },
    FlagDef { key: "thirdPersonView", label: "Вид от 3-го лица", default: 1, names: &["запрещён", "разрешён", "только техника"], hint: "Действует на всех игроков сервера." },
    FlagDef { key: "cameraShake", label: "Тряска камеры", default: 1, names: OFF_ON, hint: "Тряска от взрывов и техники." },
    FlagDef { key: "scoreTable", label: "Таблица счёта", default: 1, names: OFF_ON, hint: "Таблица убийств по клавише." },
    FlagDef { key: "deathMessages", label: "Сообщения о гибели", default: 1, names: OFF_ON, hint: "«X убит Y» в чате. Выкл — не выдаёт, кто кого." },
    FlagDef { key: "vonID", label: "Имя говорящего", default: 1, names: OFF_ON, hint: "Кто говорит по голосовой связи." },
    FlagDef { key: "mapContentFriendly", label: "Карта: свои", default: 1, names: OFF_ON, hint: "Союзники на карте. Выкл — нужна навигация по ориентирам." },
    FlagDef { key: "mapContentEnemy", label: "Карта: враги", default: 1, names: OFF_ON, hint: "Замеченные враги на карте." },
    FlagDef { key: "mapContentMines", label: "Карта: мины", default: 1, names: OFF_ON, hint: "Обнаруженные мины на карте." },
    FlagDef { key: "autoReport", label: "Автодоклад о контактах", default: 1, names: OFF_ON, hint: "Боец сам докладывает о замеченных врагах." },
    FlagDef { key: "multipleSaves", label: "Несколько сохранений", default: 1, names: OFF_ON, hint: "Для одиночной игры; на сервере почти не влияет." },
    FlagDef { key: "squadRadar", label: "Радар отряда", default: 0, names: OFF_ON, hint: "Круговой индикатор положения бойцов отряда." },
];

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(default)]
pub struct Difficulty {
    /// Писать блок сложности в профиль сервера (out\profiles\server\Users\server\server.Arma3Profile).
    pub write_profile: bool,
    pub skill_ai: f64,
    pub precision_ai: f64,
    pub flags: BTreeMap<String, u32>,
}

impl Default for Difficulty {
    fn default() -> Self {
        Difficulty { write_profile: true, skill_ai: 0.5, precision_ai: 0.5, flags: FLAGS.iter().map(|f| (f.key.to_string(), f.default)).collect() }
    }
}

impl Difficulty {
    pub fn flag(&self, f: &FlagDef) -> u32 {
        self.flags.get(f.key).copied().unwrap_or(f.default).min(f.names.len() as u32 - 1)
    }
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(default)]
pub struct ServerSettings {
    pub hostname: String,
    pub port: u16,
    /// Пароль входа на сервер; пусто — без пароля. В журнал и файлы плана не попадает.
    pub password: String,
    pub password_admin: String,
    pub max_players: u32,
    /// 0 — не проверять подписи модов, 2 — проверять.
    pub verify_signatures: u32,
    pub battleye: bool,
    pub persistent: bool,
    /// Добавлять удалённые HC в localClient[] (без ограничения канала) — только для домашней сети.
    pub remote_hc_local_client: bool,
    pub basic: BasicCfg,
    pub server_keys: LaunchKeys,
    pub hc_keys: LaunchKeys,
    pub difficulty: Difficulty,
}

impl Default for ServerSettings {
    fn default() -> Self {
        ServerSettings {
            hostname: "A3 Optimizer local".into(),
            port: 2302,
            password: String::new(),
            password_admin: String::new(),
            max_players: 8,
            verify_signatures: 0,
            battleye: false,
            persistent: true,
            remote_hc_local_client: true,
            basic: BasicCfg::default(),
            server_keys: LaunchKeys::default(),
            hc_keys: LaunchKeys { load_mission_to_memory: false, auto_init: false, ..LaunchKeys::default() },
            difficulty: Difficulty::default(),
        }
    }
}

impl ServerSettings {
    /// Значения в допустимые пределы (после чтения settings.json, где их мог править человек).
    pub fn normalize(&mut self) {
        if self.port < 1024 {
            self.port = 2302;
        }
        self.max_players = self.max_players.clamp(1, 256);
        self.verify_signatures = if self.verify_signatures == 0 { 0 } else { 2 };
        let b = &mut self.basic;
        b.max_msg_send = b.max_msg_send.clamp(16, 4096);
        b.max_size_guaranteed = b.max_size_guaranteed.clamp(64, 1300);
        b.max_size_nonguaranteed = b.max_size_nonguaranteed.clamp(64, 1300);
        b.min_bandwidth = b.min_bandwidth.clamp(8_192, 10_000_000_000);
        b.max_bandwidth = b.max_bandwidth.clamp(b.min_bandwidth, 100_000_000_000);
        b.min_error_to_send = b.min_error_to_send.clamp(0.0001, 1.0);
        b.min_error_to_send_near = b.min_error_to_send_near.clamp(0.0001, 1.0);
        b.max_packet_size = b.max_packet_size.clamp(576, 1500);
        for k in [&mut self.server_keys, &mut self.hc_keys] {
            if k.limit_fps != 0 {
                k.limit_fps = k.limit_fps.clamp(5, 1000);
            }
            k.ex_threads = k.ex_threads.clamp(-1, 7);
            k.cpu_count = k.cpu_count.min(64);
        }
        self.difficulty.skill_ai = self.difficulty.skill_ai.clamp(0.0, 1.0);
        self.difficulty.precision_ai = self.difficulty.precision_ai.clamp(0.0, 1.0);
        for f in FLAGS {
            let v = self.difficulty.flag(f);
            self.difficulty.flags.insert(f.key.to_string(), v);
        }
    }
}

/// Строка в кавычках для конфигов Arma: кавычка удваивается, переводы строк убираются.
pub fn quote(s: &str) -> String {
    format!("\"{}\"", s.replace('"', "\"\"").replace(['\r', '\n'], " "))
}

fn num(v: f64) -> String {
    let s = format!("{}", v);
    s
}

/// Выбранная миссия для class Missions: шаблон и значения параметров (имя, число).
pub struct MissionCfg<'a> {
    pub template: &'a str,
    pub params: &'a [(String, String)],
}

fn ident_ok(s: &str) -> bool {
    !s.is_empty() && s.chars().all(|c| c.is_ascii_alphanumeric() || c == '_')
}

/// server.cfg локального сервера. С миссией она стартует сама (class Missions { class M1 … }),
/// без неё первый игрок выбирает сценарий в лобби, как при хосте из меню.
/// `admins_line` — строка admins[] из server.cfg игры (кто админ без пароля).
pub fn server_cfg(s: &ServerSettings, slots: &[Slot], admins_line: &str, mission: Option<&MissionCfg>) -> String {
    let hc_ips = hc::whitelist(slots);
    let list = |v: &[String]| v.iter().map(|ip| format!("\"{}\"", ip)).collect::<Vec<_>>().join(", ");
    let local_ips: Vec<String> = if s.remote_hc_local_client { hc_ips.clone() } else { vec!["127.0.0.1".to_string()] };
    let mut t = String::new();
    t.push_str("// Написано A3 Optimizer 2 для локального сервера на этом ПК. Файл переписывается при каждом запуске.\n");
    t.push_str(&format!("hostname = {};\n", quote(&s.hostname)));
    t.push_str(&format!("password = {};\n", quote(&s.password)));
    if !s.password_admin.is_empty() {
        t.push_str(&format!("passwordAdmin = {};\n", quote(&s.password_admin)));
    }
    t.push_str(&format!("maxPlayers = {};\n", s.max_players));
    t.push_str(&format!("BattlEye = {};\n", s.battleye as u32));
    t.push_str(&format!("verifySignatures = {};\n", s.verify_signatures));
    t.push_str("allowedFilePatching = 2;\nkickDuplicate = 0;\n");
    t.push_str(&format!("headlessClients[] = {{{}}};\n", list(&hc_ips)));
    t.push_str(&format!("localClient[] = {{{}}};\n", list(&local_ips)));
    t.push_str(admins_line.trim());
    t.push('\n');
    match mission {
        Some(m) => {
            t.push_str(&format!("persistent = {};\n", s.persistent as u32));
            t.push_str("class Missions\n{\n    class M1\n    {\n");
            t.push_str(&format!("        template = {};\n        difficulty = \"Custom\";\n", quote(m.template)));
            let params: Vec<&(String, String)> = m.params.iter().filter(|(k, v)| ident_ok(k) && v.trim().parse::<f64>().is_ok()).collect();
            if !params.is_empty() {
                t.push_str("        class Params\n        {\n");
                for (k, v) in params {
                    t.push_str(&format!("            {} = {};\n", k, v.trim()));
                }
                t.push_str("        };\n");
            }
            t.push_str("    };\n};\n");
        }
        None => t.push_str("// Списка миссий нет: первый игрок выбирает сценарий в лобби.\nvoteMissionPlayers = 1;\nvoteThreshold = 0.33;\n"),
    }
    t
}

/// basic.cfg (ключ сервера -cfg): сетевые параметры.
pub fn basic_cfg(b: &BasicCfg) -> String {
    format!(
        "// Написано A3 Optimizer 2. Сетевые параметры локального сервера.\n\
MaxMsgSend = {};\nMaxSizeGuaranteed = {};\nMaxSizeNonguaranteed = {};\nMinBandwidth = {};\nMaxBandwidth = {};\n\
MinErrorToSend = {};\nMinErrorToSendNear = {};\nMaxCustomFileSize = {};\nclass sockets\n{{\n    maxPacketSize = {};\n}};\n",
        b.max_msg_send,
        b.max_size_guaranteed,
        b.max_size_nonguaranteed,
        b.min_bandwidth,
        b.max_bandwidth,
        num(b.min_error_to_send),
        num(b.min_error_to_send_near),
        b.max_custom_file_size,
        b.max_packet_size
    )
}

/// Блок сложности Custom для профиля сервера.
pub fn difficulty_block(d: &Difficulty) -> String {
    let mut t = String::from("class DifficultyPresets\n{\n    class CustomDifficulty\n    {\n        class Options\n        {\n");
    for f in FLAGS {
        t.push_str(&format!("            {} = {};\n", f.key, d.flag(f)));
    }
    t.push_str("        };\n        aiLevelPreset = 3;\n    };\n    class CustomAILevel\n    {\n");
    t.push_str(&format!("        skillAI = {};\n        precisionAI = {};\n", num(d.skill_ai), num(d.precision_ai)));
    t.push_str("    };\n};\n");
    t
}

/// Вставляет блок сложности в текст профиля: прежний class DifficultyPresets убирается,
/// остальные строки (их пишет сам сервер) сохраняются.
pub fn merge_profile(existing: &str, block: &str) -> String {
    let c: Vec<char> = existing.chars().collect();
    let lower: Vec<char> = existing.to_lowercase().chars().collect();
    let needle: Vec<char> = "class difficultypresets".chars().collect();
    let mut out = String::new();
    let mut i = 0;
    // Длины c и lower совпадают для ASCII-ключей; при расхождении (экзотический Юникод) блок просто дописывается.
    let searchable = c.len() == lower.len();
    while i < c.len() {
        let at_block = searchable && lower[i..].starts_with(&needle) && (i == 0 || !(c[i - 1].is_alphanumeric() || c[i - 1] == '_'));
        if !at_block {
            out.push(c[i]);
            i += 1;
            continue;
        }
        // Пропустить до парной закрывающей скобки и «;» после неё.
        let mut depth = 0i32;
        let mut seen = false;
        while i < c.len() {
            match c[i] {
                '{' => {
                    depth += 1;
                    seen = true;
                }
                '}' => depth -= 1,
                _ => {}
            }
            i += 1;
            if seen && depth <= 0 {
                break;
            }
        }
        while i < c.len() && (c[i] == ';' || c[i] == ' ' || c[i] == '\t') {
            i += 1;
        }
        while i < c.len() && (c[i] == '\r' || c[i] == '\n') {
            i += 1;
        }
    }
    let mut out = out.trim_end().to_string();
    if !out.is_empty() {
        out.push('\n');
    }
    out.push_str(block);
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::hc::{default_slots, Kind};

    const ADMINS: &str = "admins[] = {\"76561190000000000\"};";

    #[test]
    fn server_cfg_for_one_two_three_hcs() {
        let mut s = ServerSettings::default();
        let mut slots = default_slots();
        // 1 HC: только локальный.
        slots[1].enabled = false;
        let one = server_cfg(&s, &slots, ADMINS, None);
        assert!(one.contains("headlessClients[] = {\"127.0.0.1\"};"), "{}", one);
        assert!(one.contains("localClient[] = {\"127.0.0.1\"};"), "{}", one);
        assert!(one.contains("voteMissionPlayers = 1;") && !one.contains("class Missions"));
        assert!(one.contains("password = \"\";") && !one.contains("passwordAdmin"));
        assert!(one.contains("BattlEye = 0;") && one.contains("verifySignatures = 0;") && one.contains("maxPlayers = 8;"));
        assert!(one.contains(ADMINS));
        // 2 HC: локальный + ноутбук (план владельца по умолчанию).
        slots[1].enabled = true;
        let two = server_cfg(&s, &slots, ADMINS, None);
        assert!(two.contains("headlessClients[] = {\"127.0.0.1\", \"192.168.1.85\"};"), "{}", two);
        assert!(two.contains("localClient[] = {\"127.0.0.1\", \"192.168.1.85\"};"), "{}", two);
        // 3 HC: + второй ПК.
        slots[2].enabled = true;
        slots[2].ip = "192.168.1.90".into();
        let three = server_cfg(&s, &slots, ADMINS, None);
        assert!(three.contains("headlessClients[] = {\"127.0.0.1\", \"192.168.1.85\", \"192.168.1.90\"};"), "{}", three);
        // Три локальных HC: в списках только 127.0.0.1.
        for sl in slots.iter_mut() {
            sl.kind = Kind::Local;
            sl.enabled = true;
        }
        assert!(server_cfg(&s, &slots, ADMINS, None).contains("headlessClients[] = {\"127.0.0.1\"};"));
        // Через интернет удалённые HC не попадают в localClient[].
        let slots = {
            let mut v = default_slots();
            v[2].enabled = true;
            v[2].ip = "100.64.0.9".into();
            v
        };
        s.remote_hc_local_client = false;
        let net = server_cfg(&s, &slots, ADMINS, None);
        assert!(net.contains("headlessClients[] = {\"127.0.0.1\", \"192.168.1.85\", \"100.64.0.9\"};"), "{}", net);
        assert!(net.contains("localClient[] = {\"127.0.0.1\"};"), "{}", net);
    }

    #[test]
    fn mission_block_with_params_and_escaped_strings() {
        let mut s = ServerSettings::default();
        s.hostname = "Мой \"сервер\"".into();
        s.password = "p\"w".into();
        s.password_admin = "adm".into();
        s.max_players = 12;
        s.battleye = true;
        s.verify_signatures = 2;
        s.persistent = false;
        s.port = 2402;
        let params = vec![("NF_start".to_string(), "0".to_string()), ("NF_zeus".to_string(), " 1 ".to_string()), ("bad name".to_string(), "1".to_string()), ("NotNumber".to_string(), "x; evil = 1".to_string())];
        let cfg = server_cfg(&s, &default_slots(), ADMINS, Some(&MissionCfg { template: "Napf_Front_v21.Napf", params: &params }));
        assert!(cfg.contains("hostname = \"Мой \"\"сервер\"\"\";"), "{}", cfg);
        assert!(cfg.contains("password = \"p\"\"w\";") && cfg.contains("passwordAdmin = \"adm\";"));
        assert!(cfg.contains("maxPlayers = 12;") && cfg.contains("BattlEye = 1;") && cfg.contains("verifySignatures = 2;") && cfg.contains("persistent = 0;"));
        let want = "class Missions\n{\n    class M1\n    {\n        template = \"Napf_Front_v21.Napf\";\n        difficulty = \"Custom\";\n        class Params\n        {\n            NF_start = 0;\n            NF_zeus = 1;\n        };\n    };\n};\n";
        assert!(cfg.ends_with(want), "{}", cfg);
        assert!(!cfg.contains("evil") && !cfg.contains("bad name"));
        // Без параметров блока Params нет.
        let plain = server_cfg(&ServerSettings::default(), &default_slots(), ADMINS, Some(&MissionCfg { template: "X.Altis", params: &[] }));
        assert!(plain.contains("template = \"X.Altis\";") && !plain.contains("class Params") && plain.contains("persistent = 1;"));
        for (o, c) in [('{', '}'), ('[', ']')] {
            assert_eq!(cfg.matches(o).count(), cfg.matches(c).count());
        }
    }

    #[test]
    fn basic_cfg_presets() {
        let lan = basic_cfg(&BasicCfg::lan());
        for line in ["MaxMsgSend = 1024;", "MaxSizeGuaranteed = 512;", "MaxSizeNonguaranteed = 256;", "MinBandwidth = 5000000;", "MaxBandwidth = 1000000000;", "MinErrorToSend = 0.001;", "MinErrorToSendNear = 0.01;", "MaxCustomFileSize = 160000;", "maxPacketSize = 1400;"] {
            assert!(lan.contains(line), "{} нет в\n{}", line, lan);
        }
        let net = basic_cfg(&BasicCfg::internet());
        assert!(net.contains("MaxMsgSend = 256;") && net.contains("maxPacketSize = 1200;") && net.contains("MinErrorToSend = 0.002;"));
        assert!(net.contains("class sockets\n{\n    maxPacketSize = 1200;\n};"));
        let mut off = BasicCfg::lan();
        off.enabled = false;
        assert!(off.same_values(&BasicCfg::lan()) && !off.same_values(&BasicCfg::internet()));
    }

    #[test]
    fn launch_keys_to_arguments() {
        assert_eq!(LaunchKeys::default().common_args(), vec!["-enableHT", "-hugePages"]);
        let k = LaunchKeys { limit_fps: 120, max_mem: 8192, malloc: "tbb4malloc_bi".into(), cpu_count: 4, ex_threads: 7, enable_ht: false, huge_pages: true, ..LaunchKeys::default() };
        assert_eq!(k.common_args(), vec!["-hugePages", "-maxMem=8192", "-malloc=tbb4malloc_bi", "-cpuCount=4", "-exThreads=7"]);
        let odd = LaunchKeys { malloc: "evil dll\" -x".into(), ex_threads: 9, enable_ht: false, huge_pages: false, ..LaunchKeys::default() };
        assert!(odd.common_args().is_empty());
    }

    #[test]
    fn difficulty_block_and_profile_merge() {
        let mut d = Difficulty::default();
        d.skill_ai = 0.7;
        d.precision_ai = 0.35;
        d.flags.insert("thirdPersonView".into(), 0);
        d.flags.insert("enemyTags".into(), 99); // вне диапазона — обрезается
        let block = difficulty_block(&d);
        assert!(block.contains("skillAI = 0.7;") && block.contains("precisionAI = 0.35;") && block.contains("aiLevelPreset = 3;"));
        assert!(block.contains("thirdPersonView = 0;") && block.contains("enemyTags = 2;") && block.contains("reducedDamage = 0;"));
        for f in FLAGS {
            assert!(block.contains(&format!("{} = ", f.key)), "{}", f.key);
        }
        assert_eq!(block.matches('{').count(), block.matches('}').count());
        // Пустой профиль — только блок.
        assert_eq!(merge_profile("", &block), block);
        // Профиль, который сервер написал сам, со старым блоком: строки сервера остаются, блок один.
        let old = "version=1;\r\nblood=1;\r\nclass DifficultyPresets\r\n{\r\n\tclass CustomDifficulty\r\n\t{\r\n\t\tclass Options { thirdPersonView=1; };\r\n\t\taiLevelPreset=1;\r\n\t};\r\n};\r\nviewDistance=1000;\r\n";
        let merged = merge_profile(old, &block);
        assert!(merged.starts_with("version=1;\r\nblood=1;\r\nviewDistance=1000;\n"), "{:?}", merged);
        assert_eq!(merged.matches("class DifficultyPresets").count(), 1);
        assert!(merged.ends_with(&block));
        assert!(!merged.contains("aiLevelPreset=1"));
        // Повторное применение ничего не меняет.
        assert_eq!(merge_profile(&merged, &block), merged);
    }

    #[test]
    fn normalize_clamps_hand_edited_values() {
        let mut s = ServerSettings::default();
        s.port = 80;
        s.max_players = 0;
        s.verify_signatures = 1;
        s.basic.max_packet_size = 9000;
        s.basic.min_bandwidth = 50_000_000;
        s.basic.max_bandwidth = 1;
        s.server_keys.ex_threads = 40;
        s.difficulty.skill_ai = 7.0;
        s.difficulty.flags.clear();
        s.difficulty.flags.insert("waypoints".into(), 50);
        s.normalize();
        assert_eq!((s.port, s.max_players, s.verify_signatures), (2302, 1, 2));
        assert_eq!(s.basic.max_packet_size, 1500);
        assert!(s.basic.max_bandwidth >= s.basic.min_bandwidth);
        assert_eq!(s.server_keys.ex_threads, 7);
        assert_eq!(s.difficulty.skill_ai, 1.0);
        assert_eq!(s.difficulty.flags.len(), FLAGS.len());
        assert_eq!(s.difficulty.flags["waypoints"], 2);
    }
}
