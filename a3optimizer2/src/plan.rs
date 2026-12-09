// Turns the scan into recommendations. Every rule cites what it is based on (see MECHANICS.md).
use crate::scan::Scan;
use std::path::{Path, PathBuf};

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Verdict {
    Keep,
    Add,
    Remove,
    Skip,
    Optional,
}

impl Verdict {
    pub fn label(self) -> &'static str {
        match self {
            Verdict::Keep => "оставить",
            Verdict::Add => "добавить",
            Verdict::Remove => "убрать",
            Verdict::Skip => "не нужен",
            Verdict::Optional => "по желанию",
        }
    }
}

pub struct Param {
    pub flag: String,
    pub present: bool,
    pub verdict: Verdict,
    pub why: String,
}

pub struct CfgChange {
    pub key: &'static str,
    pub now: String,
    pub new: String,
    pub why: &'static str,
}

/// Which logical CPU threads each process gets in the split layout.
pub struct CoreLayout {
    pub client_mask: u64,
    pub server_mask: u64,
    pub hc_mask: u64,
    pub threads: u32,
}

pub struct Plan {
    pub params: Vec<Param>,
    pub cfg: Vec<CfgChange>,
    pub layout: CoreLayout,
    pub launch_line: String,
    pub files: Vec<(String, String)>,
    pub perf_summary: Vec<String>,
}

fn has_flag(cmd: &str, flag: &str) -> bool {
    let c = cmd.to_lowercase();
    let f = flag.to_lowercase();
    c.contains(&format!(" {}", f)) || c.contains(&format!("\"{}", f))
}

pub fn mask_hex(m: u64) -> String {
    format!("{:X}", m)
}

pub fn core_layout(threads: u32) -> CoreLayout {
    let t = threads.max(2).min(64);
    // Two SMT threads per physical core. Give the game window most cores, the local
    // dedicated server one core and the headless client (AI) one core.
    let cores = (t / 2).max(1);
    let (client_cores, server_cores) = if cores >= 6 { (cores - 2, 1) } else if cores >= 4 { (cores - 2, 1) } else { (cores, 0) };
    let bits = |from: u32, n: u32| -> u64 {
        let mut m = 0u64;
        for c in from..from + n {
            m |= 0b11u64 << (c * 2);
        }
        m
    };
    let client = bits(0, client_cores);
    let server = if server_cores > 0 { bits(client_cores, 1) } else { client };
    let hc = if server_cores > 0 && cores > client_cores + 1 { bits(client_cores + 1, 1) } else { server };
    CoreLayout { client_mask: client, server_mask: server, hc_mask: hc, threads: t }
}

pub fn build(scan: &Scan) -> Plan {
    let cmd = scan.rpt.as_ref().map(|r| r.cmdline.clone()).unwrap_or_default();
    let threads = scan.rpt.as_ref().map(|r| r.cpu_count).filter(|n| *n > 0).unwrap_or(scan.logical_cpus);
    let large_pages = scan.rpt.as_ref().map(|r| r.large_pages).unwrap_or(false);
    let allocator = scan.rpt.as_ref().map(|r| r.allocator.clone()).unwrap_or_default();
    let mut params = Vec::new();
    let mut p = |flag: &str, verdict: Verdict, why: String| {
        params.push(Param { flag: flag.to_string(), present: has_flag(&cmd, flag), verdict, why });
    };

    p("-enableHT", if threads > 6 { Verdict::Keep } else { Verdict::Skip },
      format!("Отдаёт фоновые задачи движка (загрузка, звук, часть симуляции) всем {} потокам, а не только физическим ядрам.", threads));
    p("-hugePages", if large_pages { Verdict::Keep } else { Verdict::Optional },
      if large_pages { format!("Журнал: большие страницы 2 МиБ доступны (HasLockMemory) и аллокатор {} их поддерживает — меньше промахов TLB.", allocator) }
      else { "Работает, только если Windows разрешает «Блокировку страниц в памяти» (secpol.msc).".into() });
    p("-skipIntro", Verdict::Keep, "Пропускает заставку-сцену в меню: быстрее старт, меньше нагрузки в меню.".into());
    p("-noSplash", Verdict::Keep, "Пропускает логотипы при запуске.".into());
    p("-world=empty", Verdict::Keep, "Меню не грузит карту — экономит память и время.".into());
    p("-exThreads=7", Verdict::Optional, "Код движка принимает только 0–7 (7 = файлы + текстуры + геометрия в отдельных потоках). Без ключа движок сам выбирает по числу ядер.".into());
    p("-cpuCount", Verdict::Skip, format!("Движок сам видит {} потоков (журнал CPUCount). Ручное значение может только урезать рабочих.", threads));
    p("-maxMem", Verdict::Skip, format!("По коду бюджет по умолчанию — около 4/5 ОЗУ (~{:.0} ГБ из {:.0}). Задавать вручную незачем.", scan.ram_gb * 0.8, scan.ram_gb));
    p("-maxVRAM", Verdict::Skip, "В журнале видеопамять напечатана 32-битным числом (%u), поэтому видно ~3.8 ГБ вместо ~12 ГБ — это только печать; внутри движок считает 64-битно.".into());
    p("-filePatching", Verdict::Remove, "Нужен только для разработки модов (грузит файлы мимо PBO, лишние проверки диска). Для игры — убрать.".into());
    p("-noLogs", Verdict::Optional, "Чуть меньше работы с диском, но без журнала не видно ошибок. Сначала исправьте ошибки скриптов (см. «Журнал»).".into());

    let mut line_parts: Vec<String> = Vec::new();
    for q in &params {
        let on = match q.verdict {
            Verdict::Keep | Verdict::Add => true,
            Verdict::Optional => q.present && q.flag != "-noLogs",
            _ => false,
        };
        if on {
            line_parts.push(q.flag.clone());
        }
    }
    line_parts.push("\"-par=%~dp0mods.par\"".into());
    let launch_line = line_parts.join(" ");

    // Arma3.cfg graphics: only GPU-side relief; the main bottleneck is the CPU (see log tab).
    let get = |k: &str| scan.cfg.get(k).cloned().unwrap_or_else(|| "—".into());
    let mut cfg = Vec::new();
    let mut c = |key: &'static str, new: &str, why: &'static str| {
        let now = get(key);
        if now != new {
            cfg.push(CfgChange { key, now, new: new.into(), why });
        }
    };
    c("multiSampleCount", "2", "MSAA 8x в Arma — один из самых дорогих режимов для видеокарты; 2x + PPAA почти не хуже на вид.");
    c("vsync", "0", "При FPS 20–70 вертикальная синхронизация добавляет рывки; ограничьте кадры в драйвере NVIDIA (141 при 144 Гц).");
    c("ppSSAO", "2", "Затенение SSAO высокого уровня дорого стоит видеокарте.");
    c("dynamicLightsQuality", "2", "Много источников света в бою (вспышки, пожары) нагружают и ЦП, и видеокарту.");
    c("GPU_MaxFramesAhead", "1", "Меньше кадров в очереди — меньше задержка ввода (FPS почти не меняется).");

    let layout = core_layout(threads);
    let game = scan.game_dir.clone().unwrap_or_else(|| PathBuf::from(r"H:\SteamLibrary\steamapps\common\Arma 3"));
    let files = output_files(scan, &game, &launch_line, &layout);

    let mut perf_summary = Vec::new();
    if let Some(r) = &scan.rpt {
        let few: Vec<_> = r.perf.iter().filter(|s| s.units > 0.0 && s.units < 60.0).collect();
        let many: Vec<_> = r.perf.iter().filter(|s| s.units >= 140.0).collect();
        let avg = |v: &Vec<&crate::scan::PerfSample>| v.iter().map(|s| s.fps).sum::<f32>() / v.len().max(1) as f32;
        if !few.is_empty() && !many.is_empty() {
            perf_summary.push(format!(
                "До 60 юнитов: в среднем {:.0} FPS. От 140 юнитов: {:.0} FPS — падение в {:.1} раза.",
                avg(&few), avg(&many), avg(&few) / avg(&many).max(1.0)
            ));
        }
        let spikes = r.perf.iter().filter(|s| s.worst_ms >= 1000.0).count();
        if !r.perf.is_empty() {
            perf_summary.push(format!("Минут с рывком дольше 1 секунды: {} из {}.", spikes, r.perf.len()));
        }
        perf_summary.push(format!("Ошибок скриптов в журнале: {}, предупреждений: {} (каждая ошибка — работа главного потока).", r.script_errors, r.warnings));
        perf_summary.push(format!("Модов подключено: {}.", r.mod_count));
    }

    Plan { params, cfg, layout, launch_line, files, perf_summary }
}

fn output_files(scan: &Scan, game: &Path, launch: &str, l: &CoreLayout) -> Vec<(String, String)> {
    let g = game.display().to_string();
    let mods = scan.rpt.as_ref().map(|r| r.mod_arg.clone()).unwrap_or_default();
    let par = if mods.is_empty() { "// моды не найдены в журнале\n".to_string() } else { format!("-mod={}\n", mods) };
    let base = "-skipIntro -noSplash -world=empty -enableHT -hugePages";

    let play = format!(
        "@echo off\r\nrem Normal play with the recommended switches.\r\nstart \"\" /high \"{g}\\arma3_x64.exe\" {launch}\r\n"
    );
    let split = format!(
        "@echo off\r\nrem Core split: local server and headless client (AI) get their own cores,\r\nrem the game window gets the rest. Needs a mission that supports HC (Antistasi does).\r\n\
start \"A3 server\" /affinity {sm} /abovenormal \"{g}\\arma3server_x64.exe\" -config=server.cfg -port=2302 -profiles=Player -name=server {base} \"-par=%~dp0mods.par\"\r\n\
timeout /t 20 /nobreak >nul\r\n\
start \"A3 HC\" /affinity {hm} /abovenormal \"{g}\\arma3_x64.exe\" -client -connect=127.0.0.1 -port=2302 -profiles=HC01 -name=hc -nosound {base} \"-par=%~dp0mods.par\"\r\n\
start \"A3 client\" /affinity {cm} /high \"{g}\\arma3_x64.exe\" -connect=127.0.0.1 -port=2302 {launch}\r\n",
        sm = mask_hex(l.server_mask), hm = mask_hex(l.hc_mask), cm = mask_hex(l.client_mask)
    );
    let mut cfg_text = String::from("// Предлагаемые значения для Arma3.cfg. Скопируйте нужные строки вручную,\n// сначала сделав копию своего файла. Остальные строки не трогайте.\n");
    for ch in build_cfg_only(scan) {
        cfg_text.push_str(&format!("{}={}; // было {}\n", ch.0, ch.1, ch.2));
    }
    vec![
        ("mods.par".into(), par),
        ("play_optimized.bat".into(), play),
        ("play_split_cores.bat".into(), split),
        ("Arma3.cfg.suggested.txt".into(), cfg_text),
    ]
}

fn build_cfg_only(scan: &Scan) -> Vec<(String, String, String)> {
    let want = [("multiSampleCount", "2"), ("vsync", "0"), ("ppSSAO", "2"), ("dynamicLightsQuality", "2"), ("GPU_MaxFramesAhead", "1")];
    want.iter()
        .map(|(k, v)| (k.to_string(), v.to_string(), scan.cfg.get(*k).cloned().unwrap_or_else(|| "—".into())))
        .filter(|(_, v, now)| v != now)
        .collect()
}

/// Папка out приложения: рядом с settings.json (корень проекта или папка exe).
pub fn out_dir() -> PathBuf {
    crate::settings::app_root().join("out")
}

/// Пишет только в папку out. Папка игры и её настройки не трогаются.
pub fn write_files(plan: &Plan, dir: &Path) -> std::io::Result<Vec<PathBuf>> {
    std::fs::create_dir_all(dir)?;
    let mut done = Vec::new();
    for (name, body) in &plan.files {
        let p = dir.join(name);
        std::fs::write(&p, body)?;
        done.push(p);
    }
    Ok(done)
}
