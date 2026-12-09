// Настройки на диске: settings.json рядом с exe (а если exe лежит в target\…, то в корне проекта).
// Сохраняется всё, что выбирает пользователь. Повреждённый файл не роняет программу:
// берутся значения по умолчанию, старый файл остаётся рядом как settings.json.bad.
use crate::hc::{self, Slot};
use crate::server::ServerSettings;
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;
use std::path::{Path, PathBuf};

pub const FILE: &str = "settings.json";

#[derive(Serialize, Deserialize, Clone, Copy, Debug, PartialEq)]
#[serde(rename_all = "snake_case")]
pub enum Mode {
    /// Сервер без списка миссий: сценарий выбирается в лобби игры.
    HostInGame,
    /// Сервер сразу стартует выбранную миссию с её параметрами.
    Dedicated,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(default)]
pub struct Settings {
    pub version: u32,
    /// Папка Arma 3; пусто — искать автоматически.
    pub game_dir: String,
    /// Последний выбранный пресет модов (имя из официального лаунчера).
    pub preset: String,
    /// Последняя выбранная миссия (шаблон, например Napf_Front_v21.Napf).
    pub mission: String,
    pub mode: Mode,
    pub split_cores: bool,
    pub balancer: bool,
    /// Сколько слотов HC показывать на вкладке (1–4).
    pub slots_shown: usize,
    pub slots: Vec<Slot>,
    pub server: ServerSettings,
    /// Выбранные значения параметров по миссиям: шаблон → (параметр → значение).
    /// Хранятся только изменённые; остальные берутся из умолчаний миссии.
    pub mission_params: BTreeMap<String, BTreeMap<String, String>>,
}

impl Default for Settings {
    fn default() -> Self {
        Settings {
            version: 1,
            game_dir: String::new(),
            preset: String::new(),
            mission: String::new(),
            mode: Mode::HostInGame,
            split_cores: true,
            balancer: true,
            slots_shown: 3,
            slots: hc::default_slots(),
            server: ServerSettings::default(),
            mission_params: BTreeMap::new(),
        }
    }
}

impl Settings {
    pub fn normalize(&mut self) {
        self.version = 1;
        hc::normalize(&mut self.slots);
        self.slots_shown = self.slots_shown.clamp(1, hc::MAX_SLOTS);
        // Включённый слот не должен оказаться скрытым.
        if let Some(last) = self.slots.iter().rposition(|s| s.enabled) {
            self.slots_shown = self.slots_shown.max(last + 1);
        }
        self.server.normalize();
        self.mission_params.retain(|_, m| !m.is_empty());
    }

    pub fn to_json(&self) -> String {
        serde_json::to_string_pretty(self).unwrap_or_else(|_| "{}".into())
    }

    pub fn from_json(text: &str) -> Result<Settings, String> {
        let mut s: Settings = serde_json::from_str(text.trim_start_matches('\u{feff}')).map_err(|e| e.to_string())?;
        s.normalize();
        Ok(s)
    }
}

/// Корень приложения по пути exe: если exe внутри папки target (cargo run, ярлык на target\release) —
/// папка проекта над ней; иначе папка самого exe.
pub fn root_for_exe(exe: &Path) -> PathBuf {
    let dir = exe.parent().unwrap_or(Path::new("."));
    for a in dir.ancestors() {
        if a.file_name().map(|n| n.eq_ignore_ascii_case("target")).unwrap_or(false) {
            if let Some(p) = a.parent() {
                return p.to_path_buf();
            }
        }
    }
    dir.to_path_buf()
}

pub fn app_root() -> PathBuf {
    std::env::current_exe().map(|e| root_for_exe(&e)).unwrap_or_else(|_| PathBuf::from("."))
}

/// Читает настройки. Вторая часть — строка для журнала (None — файл прочитан без замечаний).
pub fn load(path: &Path) -> (Settings, Option<String>) {
    let text = match std::fs::read_to_string(path) {
        Ok(t) => t,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => {
            return (Settings::default(), Some(format!("{} ещё нет — взяты значения по умолчанию", FILE)));
        }
        Err(e) => return (Settings::default(), Some(format!("{} не читается ({}) — взяты значения по умолчанию", FILE, e))),
    };
    match Settings::from_json(&text) {
        Ok(s) => (s, None),
        Err(e) => {
            // Старый файл не теряется: следующий save() его перезапишет, копия остаётся для разбора.
            let bad = path.with_extension("json.bad");
            let kept = std::fs::copy(path, &bad).is_ok();
            (
                Settings::default(),
                Some(format!(
                    "{} повреждён ({}) — взяты значения по умолчанию{}",
                    FILE,
                    e,
                    if kept { format!(", прежний файл сохранён как {}", bad.file_name().unwrap_or_default().to_string_lossy()) } else { String::new() }
                )),
            )
        }
    }
}

/// Пишет через временный файл, чтобы обрыв записи не оставил половину JSON.
pub fn save(path: &Path, s: &Settings) -> std::io::Result<()> {
    if let Some(d) = path.parent() {
        std::fs::create_dir_all(d)?;
    }
    let tmp = path.with_extension("json.tmp");
    std::fs::write(&tmp, s.to_json())?;
    std::fs::rename(&tmp, path)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::hc::{ExeKind, Kind};

    fn temp(name: &str) -> PathBuf {
        let d = std::env::temp_dir().join(format!("a3opt2-{}-{}", name, std::process::id()));
        let _ = std::fs::remove_dir_all(&d);
        std::fs::create_dir_all(&d).unwrap();
        d
    }

    fn changed() -> Settings {
        let mut s = Settings::default();
        s.preset = "Napf v21 WarKit".into();
        s.mission = "Napf_Front_v21.Napf".into();
        s.mode = Mode::Dedicated;
        s.split_cores = false;
        s.balancer = false;
        s.slots_shown = 4;
        s.slots[2].enabled = true;
        s.slots[2].ip = "192.168.1.90".into();
        s.slots[2].weight = 4;
        s.slots[3] = Slot { enabled: true, name: "Tower".into(), kind: Kind::Local, ip: String::new(), weight: 2, exe: ExeKind::Server, limit_fps: 60, note: "проба".into() };
        s.server.port = 2402;
        s.server.password = "секрет \"1\"".into();
        s.server.password_admin = "adm".into();
        s.server.max_players = 16;
        s.server.verify_signatures = 2;
        s.server.battleye = true;
        s.server.persistent = false;
        s.server.basic = crate::server::BasicCfg::internet();
        s.server.server_keys.limit_fps = 120;
        s.server.server_keys.malloc = "jemalloc_bi".into();
        s.server.hc_keys.ex_threads = 3;
        s.server.difficulty.skill_ai = 0.8;
        s.server.difficulty.flags.insert("thirdPersonView".into(), 0);
        let mut m = BTreeMap::new();
        m.insert("NF_start".to_string(), "3".to_string());
        m.insert("NF_zeus".to_string(), "0".to_string());
        s.mission_params.insert("Napf_Front_v21.Napf".into(), m);
        s
    }

    #[test]
    fn round_trip_through_json_and_disk() {
        let s = changed();
        let back = Settings::from_json(&s.to_json()).unwrap();
        assert_eq!(back, s);
        let dir = temp("roundtrip");
        let path = dir.join(FILE);
        save(&path, &s).unwrap();
        let (loaded, note) = load(&path);
        assert_eq!(loaded, s);
        assert!(note.is_none(), "{:?}", note);
        assert!(!dir.join("settings.json.tmp").exists());
        // Значения по умолчанию тоже проходят круг без изменений.
        let d = Settings::default();
        assert_eq!(Settings::from_json(&d.to_json()).unwrap(), d);
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn missing_file_gives_defaults_with_a_note() {
        let dir = temp("missing");
        let (s, note) = load(&dir.join(FILE));
        assert_eq!(s, Settings::default());
        assert!(note.unwrap().contains("по умолчанию"));
        assert_eq!(s.slots.len(), hc::MAX_SLOTS);
        assert_eq!(s.slots_shown, 3);
        assert_eq!(s.server.port, 2302);
        assert!(s.server.password.is_empty() && s.server.password_admin.is_empty());
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn corrupted_file_gives_defaults_keeps_a_copy_and_reports() {
        let dir = temp("corrupt");
        let path = dir.join(FILE);
        for junk in ["{ \"version\": 1, \"slots\": [", "не json вовсе", "", "[1,2,3]", "{\"slots\": \"строка вместо списка\"}"] {
            std::fs::write(&path, junk).unwrap();
            let (s, note) = load(&path);
            assert_eq!(s, Settings::default(), "{:?}", junk);
            let note = note.expect("нужна строка для журнала");
            assert!(note.contains("повреждён") && note.contains("settings.json.bad"), "{}", note);
            assert_eq!(std::fs::read_to_string(dir.join("settings.json.bad")).unwrap(), junk);
        }
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn partial_and_hand_edited_files_are_completed() {
        // Старый или вручную сокращённый файл: недостающее берётся из умолчаний, лишнее игнорируется.
        let s = Settings::from_json("{\"preset\": \"X\", \"unknown_key\": 5, \"server\": {\"port\": 2402, \"basic\": {\"max_msg_send\": 300}}, \"slots\": [{\"name\": \"HC01\", \"enabled\": true}]}").unwrap();
        assert_eq!(s.preset, "X");
        assert_eq!(s.server.port, 2402);
        assert_eq!(s.server.basic.max_msg_send, 300);
        assert_eq!(s.server.basic.max_packet_size, 1400);
        assert_eq!(s.server.max_players, 8);
        assert_eq!(s.slots.len(), hc::MAX_SLOTS, "недостающие слоты добавлены");
        assert_eq!(s.slots[1].name, "HC02");
        assert!(s.balancer && s.split_cores);
        // Включённый четвёртый слот не прячется.
        let s = Settings::from_json("{\"slots_shown\": 1, \"slots\": [{}, {}, {}, {\"enabled\": true}]}").unwrap();
        assert_eq!(s.slots_shown, 4);
        // BOM в начале файла (Блокнот) не мешает.
        assert!(Settings::from_json("\u{feff}{}").is_ok());
    }

    #[test]
    fn root_is_next_to_exe_or_above_target() {
        let p = |s: &str| PathBuf::from(s);
        assert_eq!(root_for_exe(&p(r"G:\Architect War\a3optimizer2\target\release\a3_optimizer2.exe")), p(r"G:\Architect War\a3optimizer2"));
        assert_eq!(root_for_exe(&p(r"G:\Architect War\a3optimizer2\target\debug\deps\a3_optimizer2-abc.exe")), p(r"G:\Architect War\a3optimizer2"));
        assert_eq!(root_for_exe(&p(r"D:\Tools\A3Opt2\a3_optimizer2.exe")), p(r"D:\Tools\A3Opt2"));
        assert_eq!(root_for_exe(&p(r"D:\Tools\Target\x86_64-pc-windows-msvc\release\a.exe")), p(r"D:\Tools"));
    }
}
