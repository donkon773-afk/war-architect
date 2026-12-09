// Лаунчер: тот же пресет модов, что в официальном лаунчере, свой локальный сервер и headless-клиенты
// из слотов (hc.rs). Запускаются только процессы; файлы игры не меняются.
use crate::hc::{self, ExeKind};
use crate::settings::{Mode, Settings};
use std::path::{Path, PathBuf};
use std::process::{Child, Command};

#[derive(Clone, Debug, Default)]
pub struct Preset {
    pub name: String,
    pub mods: Vec<PathBuf>,
    pub missing: Vec<String>,
    pub dlc: Vec<String>,
}

#[derive(Clone, Debug)]
pub struct Mission {
    pub template: String,
    pub has_hc: bool,
    pub from_mod: bool,
}

#[derive(Clone, Debug)]
pub struct Spec {
    pub role: String,
    pub exe: PathBuf,
    pub args: Vec<String>,
    pub mask: u64,
    pub priority: u32,
    /// Start only after the host owns the game port (+ delay seconds).
    pub wait_for_host: Option<f64>,
    pub profile: Option<PathBuf>,
    /// Headless-клиент (за ним следит перезапуск и чтение журнала).
    pub is_hc: bool,
    /// Переменные окружения процесса (SteamAppId для серверного exe в роли HC).
    pub env: Vec<(String, String)>,
}

pub fn launcher_dir() -> Option<PathBuf> {
    std::env::var("LOCALAPPDATA").ok().map(|b| Path::new(&b).join("Arma 3 Launcher"))
}

/// steam:ID -> folder, from the official launcher's Steam.json.
fn steam_map() -> std::collections::HashMap<String, (PathBuf, String)> {
    let mut m = std::collections::HashMap::new();
    let Some(d) = launcher_dir() else { return m };
    let Ok(t) = std::fs::read_to_string(d.join("Steam.json")) else { return m };
    let Ok(v) = serde_json::from_str::<serde_json::Value>(&t) else { return m };
    if let Some(arr) = v.get("Extensions").and_then(|e| e.as_array()) {
        for e in arr {
            let id = e.get("Id").and_then(|x| x.as_str()).unwrap_or("");
            let p = e.get("ExtensionPath").and_then(|x| x.as_str()).unwrap_or("");
            let n = e.get("DisplayName").and_then(|x| x.as_str()).unwrap_or("");
            if !id.is_empty() && !p.is_empty() {
                m.insert(id.to_string(), (PathBuf::from(p), n.to_string()));
            }
        }
    }
    m
}

fn dlc_folder(appid: &str) -> Option<&'static str> {
    Some(match appid {
        "1042220" => "gm",
        "1175380" => "spe",
        "1227700" => "vn",
        "1294440" => "csla",
        "1681170" => "ws",
        "2647760" => "rf",
        "2647830" => "ef",
        _ => return None,
    })
}

fn tags(xml: &str, tag: &str) -> Vec<String> {
    let open = format!("<{}>", tag);
    let close = format!("</{}>", tag);
    let mut v = Vec::new();
    let mut rest = xml;
    while let Some(i) = rest.find(&open) {
        let after = &rest[i + open.len()..];
        if let Some(j) = after.find(&close) {
            v.push(after[..j].trim().to_string());
            rest = &after[j + close.len()..];
        } else {
            break;
        }
    }
    v
}

pub fn parse_preset(name: &str, xml: &str, map: &std::collections::HashMap<String, (PathBuf, String)>) -> Preset {
    let mut p = Preset { name: name.to_string(), ..Default::default() };
    // Mod ids come before <dlcs-appids>; anything inside it is a DLC app id.
    let (mods_xml, dlc_xml) = match xml.find("<dlcs-appids") { Some(i) => (&xml[..i], &xml[i..]), None => (xml, "") };
    for id in tags(mods_xml, "id") {
        if let Some(local) = id.strip_prefix("local:") {
            let path = PathBuf::from(local.trim_end_matches('\\'));
            if path.exists() {
                p.mods.push(path);
            } else {
                p.missing.push(local.to_string());
            }
        } else if let Some((path, _)) = map.get(&id) {
            if path.exists() {
                p.mods.push(path.clone());
            } else {
                p.missing.push(id.clone());
            }
        } else {
            p.missing.push(id.clone());
        }
    }
    for appid in tags(dlc_xml, "id").into_iter().chain(tags(dlc_xml, "appid")) {
        if let Some(f) = dlc_folder(appid.trim()) {
            p.dlc.push(f.to_string());
        }
    }
    p
}

/// The current selection (arma3.defaultpreset2) first, then saved presets by name.
pub fn list_presets() -> Vec<Preset> {
    let mut out = Vec::new();
    let Some(d) = launcher_dir() else { return out };
    let map = steam_map();
    let dir = d.join("Presets");
    if let Ok(t) = std::fs::read_to_string(dir.join("arma3.defaultpreset2")) {
        out.push(parse_preset("Текущий выбор лаунчера", &t, &map));
    }
    let mut named: Vec<PathBuf> = std::fs::read_dir(&dir)
        .map(|r| r.flatten().map(|e| e.path()).filter(|p| p.extension().map(|e| e == "preset2").unwrap_or(false)).collect())
        .unwrap_or_default();
    named.sort();
    for p in named {
        if let Ok(t) = std::fs::read_to_string(&p) {
            let n = p.file_stem().unwrap().to_string_lossy().to_string();
            out.push(parse_preset(&n, &t, &map));
        }
    }
    out
}

/// Missions a local dedicated server can autostart: MPMissions PBOs plus templates
/// already named in the person's server.cfg (e.g. Antistasi from a mod).
pub fn list_missions(game: &Path) -> Vec<Mission> {
    let mut v = Vec::new();
    if let Ok(t) = std::fs::read_to_string(game.join("server.cfg")) {
        for line in t.lines() {
            if let Some(i) = line.find("template") {
                if let Some(q) = line[i..].split('"').nth(1) {
                    v.push(Mission { template: q.to_string(), has_hc: true, from_mod: true });
                }
            }
        }
    }
    if let Ok(rd) = std::fs::read_dir(game.join("MPMissions")) {
        let mut files: Vec<PathBuf> = rd.flatten().map(|e| e.path()).filter(|p| p.extension().map(|e| e == "pbo").unwrap_or(false)).collect();
        files.sort();
        for f in files {
            let has_hc = std::fs::read(&f).map(|b| b.windows(16).any(|w| w == b"HeadlessClient_F")).unwrap_or(false);
            let template = f.file_stem().unwrap().to_string_lossy().to_string();
            v.push(Mission { template, has_hc, from_mod: false });
        }
    }
    v
}

/// Строка admins[] из server.cfg игры: кто админ без пароля.
pub fn admins_from(game: &Path) -> String {
    std::fs::read_to_string(game.join("server.cfg"))
        .ok()
        .and_then(|t| t.lines().find(|l| l.trim_start().starts_with("admins[]")).map(|l| l.trim().to_string()))
        .unwrap_or_else(|| "admins[] = {};".into())
}

/// Space-free 8.3 form of an existing path (e.g. C:\Users\Admin\DOCUME~1\CRAFTA~1\...).
/// The server ignored -config when the path had spaces ("Craft Anything") and a mixed slash,
/// so paths we pass to the game go through this; falls back to the normal path.
pub fn arg_path(p: &Path) -> String {
    let full = p.display().to_string().replace('/', "\\");
    #[cfg(windows)]
    {
        let wide: Vec<u16> = full.encode_utf16().chain(std::iter::once(0)).collect();
        let mut buf = vec![0u16; 1024];
        let n = unsafe { sys::GetShortPathNameW(wide.as_ptr(), buf.as_mut_ptr(), buf.len() as u32) } as usize;
        if n > 0 && n < buf.len() {
            return String::from_utf16_lossy(&buf[..n]);
        }
    }
    full
}

pub fn mod_arg(p: &Preset, extra: &[PathBuf]) -> String {
    let mut parts: Vec<String> = p.dlc.clone();
    parts.extend(p.mods.iter().map(|m| m.display().to_string()));
    parts.extend(extra.iter().map(|m| arg_path(m)));
    format!("-mod={}", parts.join(";"))
}

/// Пресет с мостом разработки (@Arma3MCP_Dev) читает код из файлов игры: серверу и игре нужен -filePatching.
pub fn dev_preset(preset: &Preset) -> bool {
    preset.mods.iter().any(|m| m.to_string_lossy().to_ascii_lowercase().contains("arma3mcp_dev"))
}

/// Папка профиля локального HC: HC01 — в папке игры (как в прежних рабочих запусках), остальные — в out\profiles.
pub fn hc_profile(game: &Path, out: &Path, name: &str) -> PathBuf {
    if name.eq_ignore_ascii_case("HC01") {
        game.join("HC01")
    } else {
        out.join("profiles").join(name)
    }
}

/// Оба режима запускают свой локальный сервер: хост из меню игры выкидывает второй вход с того же
/// Steam-аккаунта («failed Steam checks: Invalid ticket»), а сервер со списком headlessClients[] пускает HC.
/// `wait_for_host` — секунд после запуска. Удалённые HC здесь не запускаются: они приходят сами.
pub fn plan(game: &Path, out: &Path, preset: &Preset, mission: Option<&Mission>, st: &Settings, threads: u32) -> Vec<Spec> {
    let exe = game.join("arma3_x64.exe");
    let server_exe = game.join("arma3server_x64.exe");
    let srv = &st.server;
    let lay = hc::layout(threads, &st.slots, st.split_cores);
    let balancer = out.join("@A3Opt_HC");
    let dev = dev_preset(preset);
    let mut v = Vec::new();

    let cfg = out.join("launcher").join("server.cfg");
    let prof = out.join("profiles").join("server");
    let _ = std::fs::create_dir_all(&prof);
    let mut sa: Vec<String> = vec![format!("-config={}", arg_path(&cfg))];
    if srv.basic.enabled {
        sa.push(format!("-cfg={}", arg_path(&out.join("launcher").join("basic.cfg"))));
    }
    sa.push(format!("-profiles={}", arg_path(&prof)));
    sa.push(format!("-port={}", srv.port));
    sa.push("-name=server".into());
    sa.push("-world=empty".into());
    sa.extend(srv.server_keys.common_args());
    if srv.server_keys.limit_fps > 0 {
        sa.push(format!("-limitFPS={}", srv.server_keys.limit_fps));
    }
    sa.push(mod_arg(preset, &[]));
    if st.mode == Mode::Dedicated && mission.is_some() {
        if srv.server_keys.auto_init {
            sa.push("-autoInit".into());
        }
        if srv.server_keys.load_mission_to_memory {
            sa.push("-loadMissionToMemory".into());
        }
    }
    if st.balancer {
        sa.push(format!("-serverMod={}", arg_path(&balancer)));
    }
    if dev || srv.server_keys.file_patching {
        sa.push("-filePatching".into());
    }
    let server_role = if st.mode == Mode::HostInGame { "Хост-сервер (фон)" } else { "Локальный сервер" };
    v.push(Spec { role: server_role.into(), exe: server_exe.clone(), args: sa, mask: lay.server, priority: 0x80, wait_for_host: None, profile: Some(prof), is_hc: false, env: Vec::new() });

    let password: Option<String> = (!srv.password.is_empty()).then(|| format!("-password={}", srv.password));
    let mut client_args: Vec<String> = ["-skipIntro", "-noSplash", "-world=empty", "-enableHT", "-hugePages"].iter().map(|s| s.to_string()).collect();
    client_args.push("-connect=127.0.0.1".into());
    client_args.push(format!("-port={}", srv.port));
    client_args.extend(password.clone());
    client_args.push(mod_arg(preset, &[]));
    if dev || srv.server_keys.file_patching {
        client_args.push("-filePatching".into());
    }
    v.push(Spec { role: "Игра".into(), exe: exe.clone(), args: client_args, mask: lay.game, priority: 0x80, wait_for_host: Some(15.0), profile: None, is_hc: false, env: Vec::new() });

    for (i, slot) in hc::local(&st.slots).into_iter().enumerate() {
        let prof = hc_profile(game, out, &slot.name);
        let _ = std::fs::create_dir_all(&prof);
        let mut args: Vec<String> = vec![
            "-client".into(),
            "-connect=127.0.0.1".into(),
            format!("-port={}", srv.port),
            format!("-name={}", slot.name),
            format!("-profiles={}", arg_path(&prof)),
            "-nosound".into(),
            "-skipIntro".into(),
            "-noSplash".into(),
            "-world=empty".into(),
        ];
        args.extend(password.clone());
        args.extend(srv.hc_keys.common_args());
        if slot.limit_fps > 0 {
            args.push(format!("-limitFPS={}", slot.limit_fps));
        }
        if srv.hc_keys.file_patching {
            args.push("-filePatching".into());
        }
        args.push(mod_arg(preset, &[]));
        // Серверный exe в роли HC — под номером инструмента «Arma 3 Server» (233780), как в комплекте удалённого HC.
        let (hc_exe, env) = match slot.exe {
            ExeKind::Game => (exe.clone(), Vec::new()),
            ExeKind::Server => (server_exe.clone(), vec![("SteamAppId".to_string(), "233780".to_string()), ("SteamGameId".to_string(), "233780".to_string())]),
        };
        let delay = 30.0 + i as f64 * 20.0;
        let mask = lay.hc.get(i).map(|(_, m)| *m).unwrap_or(!0);
        v.push(Spec { role: slot.name.clone(), exe: hc_exe, args, mask, priority: 0x8000, wait_for_host: Some(delay), profile: Some(prof), is_hc: true, env });
    }
    v
}

/// Описание процесса для файла плана. Пароль сервера в файл не попадает.
pub fn describe(s: &Spec) -> String {
    let args: Vec<String> = s
        .args
        .iter()
        .map(|a| if a.starts_with("-password=") { "-password=***".to_string() } else if a.contains(' ') { format!("\"{}\"", a) } else { a.clone() })
        .collect();
    format!("[{}] mask={:X} wait={:?}\n\"{}\" {}\n", s.role, s.mask, s.wait_for_host, s.exe.display(), args.join(" "))
}

#[cfg(windows)]
mod sys {
    use std::ffi::c_void;
    #[link(name = "kernel32")]
    extern "system" {
        pub fn SetProcessAffinityMask(h: *mut c_void, mask: usize) -> i32;
        pub fn SetPriorityClass(h: *mut c_void, class: u32) -> i32;
        pub fn GetShortPathNameW(long: *const u16, short: *mut u16, len: u32) -> u32;
    }
    #[link(name = "iphlpapi")]
    extern "system" {
        pub fn GetExtendedUdpTable(t: *mut u8, size: *mut u32, order: i32, af: u32, class: u32, reserved: u32) -> u32;
    }
}

pub fn spawn(s: &Spec) -> std::io::Result<Child> {
    if let Some(p) = &s.profile {
        let _ = std::fs::create_dir_all(p);
    }
    let child = Command::new(&s.exe).args(&s.args).envs(s.env.iter().map(|(k, v)| (k.as_str(), v.as_str()))).current_dir(s.exe.parent().unwrap_or(Path::new("."))).spawn()?;
    #[cfg(windows)]
    {
        use std::os::windows::io::AsRawHandle;
        let h = child.as_raw_handle();
        unsafe {
            if s.mask != 0 && s.mask != !0 {
                sys::SetProcessAffinityMask(h as _, s.mask as usize);
            }
            sys::SetPriorityClass(h as _, s.priority);
        }
    }
    Ok(child)
}

/// Process id that owns a local UDP port (IPv4), read from the OS table without touching the port.
pub fn udp_port_owner(port: u16) -> Option<u32> {
    #[cfg(windows)]
    unsafe {
        let mut size: u32 = 0;
        sys::GetExtendedUdpTable(std::ptr::null_mut(), &mut size, 0, 2, 1, 0);
        if size == 0 {
            return None;
        }
        let mut buf = vec![0u8; size as usize + 64];
        if sys::GetExtendedUdpTable(buf.as_mut_ptr(), &mut size, 0, 2, 1, 0) != 0 {
            return None;
        }
        let n = u32::from_le_bytes(buf[0..4].try_into().ok()?) as usize;
        for i in 0..n {
            let o = 4 + i * 12;
            if o + 12 > buf.len() {
                break;
            }
            let p = u32::from_le_bytes(buf[o + 4..o + 8].try_into().ok()?);
            let local = u16::from_be((p & 0xffff) as u16);
            if local == port {
                return Some(u32::from_le_bytes(buf[o + 8..o + 12].try_into().ok()?));
            }
        }
        None
    }
    #[cfg(not(windows))]
    {
        let _ = port;
        None
    }
}

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum HcLog {
    Loading,
    InMission,
    SteamKicked,
    GaveUp,
    Kicked,
}

fn newest_rpt(dir: &Path, since: Option<std::time::SystemTime>) -> Option<PathBuf> {
    let mut best: Option<(std::time::SystemTime, PathBuf)> = None;
    for e in std::fs::read_dir(dir).ok()?.flatten() {
        if e.path().extension().map(|x| x == "rpt").unwrap_or(false) {
            let m = e.metadata().ok()?.modified().ok()?;
            if since.map(|s| m < s).unwrap_or(false) {
                continue;
            }
            if best.as_ref().map(|(t, _)| m > *t).unwrap_or(true) {
                best = Some((m, e.path()));
            }
        }
    }
    best.map(|(_, p)| p)
}

/// Reads the HC's own log: where it is and why it stopped. Only logs written after `since`.
pub fn hc_log(dir: &Path, since: Option<std::time::SystemTime>) -> Option<(HcLog, String)> {
    let p = newest_rpt(dir, since)?;
    let b = std::fs::read(&p).ok()?;
    let start = b.len().saturating_sub(256 * 1024);
    let t = String::from_utf8_lossy(&b[start..]).to_string();
    let mut state = HcLog::Loading;
    for l in t.lines() {
        if l.contains("failed Steam checks") {
            state = HcLog::SteamKicked;
        } else if l.contains("Couldn't connect") {
            state = HcLog::GaveUp;
        } else if l.contains("isHeadlessClient=true") {
            state = HcLog::InMission;
        } else if l.contains("You were kicked") || l.contains("Kicked off") {
            state = HcLog::Kicked;
        }
    }
    let last = t.lines().rev().map(|l| l.trim()).find(|l| !l.is_empty()).unwrap_or("").chars().take(140).collect();
    Some((state, last))
}

/// Kept for the old call sites: last line of the newest log.
pub fn rpt_tail(dir: &Path) -> Option<String> {
    hc_log(dir, None).map(|(_, l)| l)
}

pub enum PState {
    Waiting,
    Running(Child),
    Exited(String),
    Failed(String),
}

pub struct Proc {
    pub spec: Spec,
    pub state: PState,
    pub started: Option<f64>,
    pub started_wall: Option<std::time::SystemTime>,
    pub attempts: u32,
    pub retry_at: Option<f64>,
    pub log: Option<(HcLog, String)>,
}

pub struct Session {
    pub procs: Vec<Proc>,
    /// Set when the server shows signs it ran without our server.cfg (its BattlEye folder came back).
    pub config_ignored: bool,
    pub server_profile: Option<PathBuf>,
    pub host_seen: Option<f64>,
    pub mode: Mode,
    pub port: u16,
    /// Следить за появлением папки BattlEye (признак того, что сервер не прочитал наш server.cfg).
    pub watch_battleye: bool,
    pub last_poll: f64,
    pub t0: f64,
}

pub const HC_RETRIES: u32 = 4;

fn launch(p: &mut Proc, now: f64) {
    p.attempts += 1;
    p.started = Some(now);
    p.started_wall = Some(std::time::SystemTime::now() - std::time::Duration::from_secs(2));
    p.retry_at = None;
    p.state = match spawn(&p.spec) { Ok(c) => PState::Running(c), Err(e) => PState::Failed(e.to_string()) };
}

impl Session {
    pub fn start(specs: Vec<Spec>, mode: Mode, port: u16, watch_battleye: bool, now: f64) -> Session {
        let mut procs: Vec<Proc> = specs
            .into_iter()
            .map(|s| Proc { spec: s, state: PState::Waiting, started: None, started_wall: None, attempts: 0, retry_at: None, log: None })
            .collect();
        for p in procs.iter_mut().filter(|p| p.spec.wait_for_host.is_none()) {
            launch(p, now);
        }
        let server_profile = procs.iter().find(|p| p.spec.wait_for_host.is_none()).and_then(|p| p.spec.profile.clone());
        Session { procs, config_ignored: false, server_profile, host_seen: None, mode, port, watch_battleye, last_poll: 0.0, t0: now }
    }

    fn server_alive(&mut self) -> bool {
        self.procs.iter_mut().any(|p| {
            if p.spec.wait_for_host.is_some() {
                return false;
            }
            match &mut p.state {
                PState::Running(c) => matches!(c.try_wait(), Ok(None)),
                _ => false,
            }
        })
    }

    /// Called every frame; polls once a second. Starts the game and HCs on their delays and
    /// restarts an HC that gave up connecting while the server is still up.
    pub fn update(&mut self, now: f64) {
        if now - self.last_poll < 1.0 {
            return;
        }
        self.last_poll = now;
        if self.host_seen.is_none() && udp_port_owner(self.port).is_some() {
            self.host_seen = Some(now);
        }
        if !self.config_ignored && self.watch_battleye {
            if let Some(p) = &self.server_profile {
                self.config_ignored = p.join("BattlEye").exists();
            }
        }
        let server_up = self.server_alive();
        for p in self.procs.iter_mut() {
            let is_hc = p.spec.is_hc;
            if is_hc && p.started_wall.is_some() {
                p.log = p.spec.profile.as_ref().and_then(|d| hc_log(d, p.started_wall));
            }
            if let PState::Running(c) = &mut p.state {
                if let Ok(Some(st)) = c.try_wait() {
                    let code = st.code().unwrap_or(-1);
                    let why = if is_hc { p.spec.profile.as_ref().and_then(|d| hc_log(d, p.started_wall)).map(|(s, _)| s) } else { None };
                    p.state = PState::Exited(match why {
                        Some(HcLog::SteamKicked) => "выкинут проверкой Steam (сервер не пустил HC)".into(),
                        Some(HcLog::GaveUp) => format!("не дождался сервера (код {})", code),
                        Some(HcLog::Kicked) => "выкинут сервером".into(),
                        _ => format!("завершён (код {})", code),
                    });
                    if is_hc && server_up && why != Some(HcLog::SteamKicked) && p.attempts <= HC_RETRIES {
                        p.retry_at = Some(now + 15.0);
                    }
                }
            }
            if matches!(p.state, PState::Waiting) && now - self.t0 >= p.spec.wait_for_host.unwrap_or(0.0) {
                launch(p, now);
            }
            if let Some(t) = p.retry_at {
                if now >= t && server_up {
                    launch(p, now);
                }
            }
        }
    }

    pub fn restart_hcs(&mut self, now: f64) {
        for p in self.procs.iter_mut().filter(|p| p.spec.is_hc) {
            if let PState::Running(c) = &mut p.state {
                let _ = c.kill();
            }
            p.attempts = 0;
            launch(p, now);
        }
    }

    pub fn stop_hcs(&mut self) {
        for p in self.procs.iter_mut().filter(|p| p.spec.is_hc) {
            p.retry_at = None;
            match &mut p.state {
                PState::Running(c) => {
                    let _ = c.kill();
                    p.state = PState::Exited("остановлен".into());
                }
                PState::Waiting => p.state = PState::Exited("отменён".into()),
                _ => {}
            }
        }
    }

    /// Stops everything this session started (server, game, HCs).
    pub fn stop_all(&mut self) {
        for p in self.procs.iter_mut() {
            p.retry_at = None;
            if let PState::Running(c) = &mut p.state {
                let _ = c.kill();
            }
            p.state = PState::Exited("остановлен".into());
        }
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    use crate::hc::Kind;

    fn preset() -> Preset {
        Preset { name: "t".into(), mods: vec![PathBuf::from(r"Z:\mods\@cba")], missing: vec![], dlc: vec!["ws".into()] }
    }

    fn has(s: &Spec, a: &str) -> bool {
        s.args.iter().any(|x| x == a)
    }

    #[test]
    fn default_plan_is_server_game_and_one_local_hc() {
        let st = Settings::default();
        let game = Path::new(r"Z:\Arma 3");
        let out = std::env::temp_dir().join(format!("a3opt2-plan-{}", std::process::id()));
        let v = plan(game, &out, &preset(), None, &st, 12);
        assert_eq!(v.len(), 3, "удалённый HC02 лаунчером не запускается");
        let (srv, game_spec, hc1) = (&v[0], &v[1], &v[2]);
        assert!(srv.exe.ends_with("arma3server_x64.exe") && !srv.is_hc && srv.wait_for_host.is_none());
        assert!(srv.args[0].starts_with("-config=") && srv.args[1].starts_with("-cfg=") && srv.args[1].ends_with("basic.cfg"));
        assert!(has(srv, "-port=2302") && has(srv, "-enableHT") && has(srv, "-hugePages") && has(srv, "-name=server"));
        assert!(srv.args.iter().any(|a| a.starts_with("-serverMod=")));
        assert!(!has(srv, "-autoInit"), "без миссии автозапуска нет");
        assert!(!srv.args.iter().any(|a| a.starts_with("-limitFPS") || a.starts_with("-maxMem") || a == "-filePatching"));
        assert_eq!((srv.mask, game_spec.mask, hc1.mask), (0x3C0, 0x03F, 0xC00));
        assert!(has(game_spec, "-connect=127.0.0.1") && !game_spec.args.iter().any(|a| a.starts_with("-password")));
        assert!(hc1.is_hc && hc1.role == "HC01" && hc1.exe.ends_with("arma3_x64.exe") && hc1.env.is_empty());
        assert!(has(hc1, "-client") && has(hc1, "-name=HC01") && has(hc1, "-nosound") && hc1.wait_for_host == Some(30.0));
        assert_eq!(hc1.profile.as_deref(), Some(game.join("HC01").as_path()));
        assert!(v.iter().all(|s| s.args.iter().any(|a| a.starts_with("-mod=ws;"))));
        let _ = std::fs::remove_dir_all(&out);
    }

    #[test]
    fn three_local_hcs_with_keys_password_and_mission() {
        let mut st = Settings::default();
        st.mode = Mode::Dedicated;
        st.slots[1].kind = Kind::Local;
        st.slots[1].exe = ExeKind::Server;
        st.slots[2].kind = Kind::Local;
        st.slots[2].enabled = true;
        st.slots[2].limit_fps = 60;
        st.server.port = 2402;
        st.server.password = "pw 1".into();
        st.server.basic.enabled = false;
        st.server.server_keys.limit_fps = 120;
        st.server.server_keys.max_mem = 8192;
        st.server.hc_keys.ex_threads = 3;
        st.server.hc_keys.huge_pages = false;
        let game = Path::new(r"Z:\Arma 3");
        let out = std::env::temp_dir().join(format!("a3opt2-plan3-{}", std::process::id()));
        let m = Mission { template: "X.Altis".into(), has_hc: true, from_mod: false };
        let v = plan(game, &out, &preset(), Some(&m), &st, 12);
        assert_eq!(v.iter().map(|s| s.role.as_str()).collect::<Vec<_>>(), vec!["Локальный сервер", "Игра", "HC01", "HC02", "HC03"]);
        let srv = &v[0];
        assert!(!srv.args.iter().any(|a| a.starts_with("-cfg=")), "basic.cfg выключен");
        assert!(has(srv, "-port=2402") && has(srv, "-limitFPS=120") && has(srv, "-maxMem=8192") && has(srv, "-autoInit") && has(srv, "-loadMissionToMemory"));
        assert_eq!(v.iter().map(|s| s.mask).collect::<Vec<_>>(), vec![0x030, 0x00F, 0x0C0, 0x300, 0xC00]);
        assert_eq!(v.iter().map(|s| s.wait_for_host).collect::<Vec<_>>(), vec![None, Some(15.0), Some(30.0), Some(50.0), Some(70.0)]);
        // Пароль получают игра и все HC; в описание плана он не попадает.
        for s in &v[1..] {
            assert!(has(s, "-password=pw 1"), "{}", s.role);
            let d = describe(s);
            assert!(d.contains("-password=***") && !d.contains("pw 1"), "{}", d);
        }
        let hc2 = &v[3];
        assert!(hc2.exe.ends_with("arma3server_x64.exe"));
        assert_eq!(hc2.env, vec![("SteamAppId".to_string(), "233780".to_string()), ("SteamGameId".to_string(), "233780".to_string())]);
        assert_eq!(hc2.profile.as_deref(), Some(out.join("profiles").join("HC02").as_path()));
        let hc3 = &v[4];
        assert!(has(hc3, "-limitFPS=60") && has(hc3, "-exThreads=3") && has(hc3, "-enableHT") && !has(hc3, "-hugePages"));
        // Без разделения ядер маска у всех «все ядра».
        st.split_cores = false;
        assert!(plan(game, &out, &preset(), Some(&m), &st, 12).iter().all(|s| s.mask == !0));
        // Все слоты выключены: только сервер и игра.
        for s in st.slots.iter_mut() {
            s.enabled = false;
        }
        assert_eq!(plan(game, &out, &preset(), Some(&m), &st, 12).len(), 2);
        let _ = std::fs::remove_dir_all(&out);
    }

    #[test]
    fn dev_preset_turns_file_patching_on() {
        let mut p = preset();
        let st = Settings::default();
        let out = std::env::temp_dir().join(format!("a3opt2-plandev-{}", std::process::id()));
        assert!(!dev_preset(&p));
        p.mods.push(PathBuf::from(r"H:\Arma 3\@Arma3MCP_Dev"));
        assert!(dev_preset(&p));
        let v = plan(Path::new(r"Z:\Arma 3"), &out, &p, None, &st, 12);
        assert!(has(&v[0], "-filePatching") && has(&v[1], "-filePatching") && !has(&v[2], "-filePatching"));
        let _ = std::fs::remove_dir_all(&out);
    }
}
