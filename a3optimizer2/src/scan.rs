// Reads this PC and the game's own files (read-only): hardware, Arma3.cfg, latest .rpt log.
use std::collections::BTreeMap;
use std::path::{Path, PathBuf};

pub const GAME_DIR_CANDIDATES: &[&str] = &[
    r"H:\SteamLibrary\steamapps\common\Arma 3",
    r"C:\SteamLibrary\steamapps\common\Arma 3",
    r"E:\SteamLibrary\steamapps\common\Arma 3",
    r"D:\SteamLibrary\steamapps\common\Arma 3",
    r"G:\SteamLibrary\steamapps\common\Arma 3",
    r"C:\Program Files (x86)\Steam\steamapps\common\Arma 3",
];

#[derive(Clone, Debug, Default)]
pub struct PerfSample {
    pub minute: usize,
    pub fps: f32,
    pub low1: f32,
    pub units: f32,
    pub worst_ms: f32,
}

#[derive(Clone, Debug, Default)]
pub struct RptInfo {
    pub path: PathBuf,
    pub cmdline: String,
    pub mod_arg: String,
    pub mod_count: usize,
    pub version: String,
    pub allocator: String,
    pub large_pages: bool,
    pub cpu_count: u32,
    pub cpu_name: String,
    pub gpu_name: String,
    pub vram_logged: u64,
    pub lines: usize,
    pub script_errors: usize,
    pub warnings: usize,
    pub perf: Vec<PerfSample>,
}

#[derive(Clone, Debug, Default)]
pub struct Scan {
    pub logical_cpus: u32,
    pub ram_gb: f32,
    pub game_dir: Option<PathBuf>,
    pub cfg_path: Option<PathBuf>,
    pub cfg: BTreeMap<String, String>,
    pub rpt: Option<RptInfo>,
    pub headless_profile: bool,
    pub server_cfg: bool,
}

#[repr(C)]
struct MemoryStatusEx {
    length: u32,
    memory_load: u32,
    total_phys: u64,
    avail_phys: u64,
    total_page_file: u64,
    avail_page_file: u64,
    total_virtual: u64,
    avail_virtual: u64,
    avail_extended_virtual: u64,
}

#[cfg(windows)]
#[link(name = "kernel32")]
extern "system" {
    fn GlobalMemoryStatusEx(buf: *mut MemoryStatusEx) -> i32;
}

fn ram_gb() -> f32 {
    #[cfg(windows)]
    unsafe {
        let mut m: MemoryStatusEx = std::mem::zeroed();
        m.length = std::mem::size_of::<MemoryStatusEx>() as u32;
        if GlobalMemoryStatusEx(&mut m) != 0 {
            return m.total_phys as f32 / (1024.0 * 1024.0 * 1024.0);
        }
    }
    0.0
}

pub fn parse_cfg(text: &str) -> BTreeMap<String, String> {
    let mut map = BTreeMap::new();
    for line in text.lines() {
        let line = line.trim();
        if let Some((k, v)) = line.split_once('=') {
            let v = v.trim().trim_end_matches(';').trim().trim_matches('"').trim();
            map.insert(k.trim().to_string(), v.to_string());
        }
    }
    map
}

fn num_after(s: &str, key: &str) -> Option<f32> {
    let i = s.find(key)? + key.len();
    let rest = s[i..].trim_start();
    let n: String = rest.chars().take_while(|c| c.is_ascii_digit() || *c == '.').collect();
    n.parse().ok()
}

pub fn parse_rpt(path: &Path) -> Option<RptInfo> {
    let bytes = std::fs::read(path).ok()?;
    let text = String::from_utf8_lossy(&bytes);
    let mut info = RptInfo { path: path.to_path_buf(), ..Default::default() };
    let mut minute = 0usize;
    for (i, line) in text.lines().enumerate() {
        info.lines += 1;
        if i < 40 {
            if line.starts_with("== \"") {
                info.cmdline = line[3..].to_string();
                if let Some(p) = line.find("\"-mod=") {
                    let rest = &line[p + 6..];
                    let end = rest.find('"').unwrap_or(rest.len());
                    info.mod_arg = rest[..end].to_string();
                } else if let Some(p) = line.find(" -mod=") {
                    let rest = &line[p + 6..];
                    let end = rest.find(" -").unwrap_or(rest.len());
                    info.mod_arg = rest[..end].to_string();
                }
                info.mod_count = info.mod_arg.split(';').filter(|s| !s.trim().is_empty()).count();
            }
            if let Some(v) = line.strip_prefix("Version: ") {
                info.version = v.trim().to_string();
            }
            if let Some(v) = line.strip_prefix("Allocator: ") {
                let name = v.rsplit('\\').next().unwrap_or(v);
                info.allocator = name.split(' ').next().unwrap_or(name).to_string();
            }
            if line.starts_with("PhysMem:") {
                info.large_pages = line.contains("2.0 MiB") && line.contains("HasLockMemory");
                if let Some(n) = num_after(line, "CPUCount :") {
                    info.cpu_count = n as u32;
                }
            }
            if let Some(v) = line.strip_prefix("CPU: ") {
                info.cpu_name = v.trim().to_string();
            }
        }
        if line.contains("adapter description :") {
            info.gpu_name = line.split(':').last().unwrap_or("").trim().to_string();
        }
        if line.contains("dedicated video memory :") {
            info.vram_logged = line.split(':').last().unwrap_or("0").trim().parse().unwrap_or(0);
        }
        if line.contains("Error in expression") {
            info.script_errors += 1;
        }
        if line.contains("Warning Message") {
            info.warnings += 1;
        }
        // The person's own performance monitor (NAPF) writes one PERF2 line per minute.
        if line.contains("|PERF2|fps") {
            let fps = num_after(line, "|PERF2|fps").unwrap_or(0.0);
            let low1 = num_after(line, "1%-low").unwrap_or(0.0);
            let worst = line
                .split('|')
                .find(|p| p.contains("мс") && !p.contains('>'))
                .and_then(|p| p.split_whitespace().find_map(|t| t.parse::<f32>().ok()))
                .unwrap_or(0.0);
            let units = line
                .split('|')
                .find(|p| p.contains("юнитов"))
                .and_then(|p| num_after(p, "юнитов"))
                .unwrap_or(0.0);
            info.perf.push(PerfSample { minute, fps, low1, units, worst_ms: worst });
            minute += 1;
        }
    }
    Some(info)
}

fn latest_rpt() -> Option<PathBuf> {
    let base = std::env::var("LOCALAPPDATA").ok()?;
    let dir = Path::new(&base).join("Arma 3");
    let mut best: Option<(std::time::SystemTime, PathBuf)> = None;
    for e in std::fs::read_dir(dir).ok()?.flatten() {
        let name = e.file_name().to_string_lossy().to_lowercase();
        // Client logs only (arma3_x64_*.rpt), not the dedicated server's.
        if name.starts_with("arma3_x64_") && name.ends_with(".rpt") {
            if let Ok(m) = e.metadata().and_then(|m| m.modified()) {
                if best.as_ref().map(|(t, _)| m > *t).unwrap_or(true) {
                    best = Some((m, e.path()));
                }
            }
        }
    }
    best.map(|(_, p)| p)
}

pub fn scan() -> Scan {
    let mut s = Scan::default();
    s.logical_cpus = std::thread::available_parallelism().map(|n| n.get() as u32).unwrap_or(1);
    s.ram_gb = ram_gb();
    s.game_dir = GAME_DIR_CANDIDATES
        .iter()
        .map(PathBuf::from)
        .find(|p| p.join("arma3_x64.exe").exists());

    let mut cfgs: Vec<PathBuf> = Vec::new();
    if let Ok(up) = std::env::var("USERPROFILE") {
        cfgs.push(Path::new(&up).join(r"Documents\Arma 3\Arma3.cfg"));
    }
    if let Some(g) = &s.game_dir {
        cfgs.push(g.join(r"Player\Users\Admin\Arma3.cfg"));
    }
    cfgs.push(PathBuf::from(r"C:\SteamLibrary\steamapps\common\Arma 3\Player\Users\Admin\Arma3.cfg"));
    for c in cfgs {
        if let Ok(t) = std::fs::read_to_string(&c) {
            s.cfg = parse_cfg(&t);
            s.cfg_path = Some(c);
            break;
        }
    }
    if let Some(g) = &s.game_dir {
        s.headless_profile = g.join("HC01").exists();
        s.server_cfg = g.join("server.cfg").exists();
    }
    s.rpt = latest_rpt().and_then(|p| parse_rpt(&p));
    s
}
