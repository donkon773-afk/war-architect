// A3 Optimizer 2: лаунчер локального сервера Arma 3 и headless-клиентов (локальных и удалённых),
// параметры сервера и сценария, плюс прежние вкладки-советы по производительности.
// Файлы игры только читаются; всё своё программа пишет в папку out и settings.json.
mod hc;
mod launcher;
mod mission;
mod pbo;
mod pbo_read;
mod plan;
mod scan;
mod server;
mod settings;
mod ui;

use hc::{ExeKind, Kind};
use macroquad::prelude::*;
use plan::{Plan, Verdict};
use scan::Scan;
use settings::{Mode, Settings};
use std::path::PathBuf;
use ui::{Field, Ui, ACCENT, BAD, BG, BLUE, DIM, LINE, OK, PANEL, PANEL2, TXT};

const TITLE: &str = "A3 Optimizer 2";
const TABS: [&str; 9] = ["Лаунчер", "HC", "Сервер", "Сценарий", "Обзор", "Запуск", "Графика", "Ядра", "Журнал FPS"];
const SRV_PAGES: [&str; 4] = ["Основное", "Сеть (basic.cfg)", "Ключи запуска", "Сложность"];

struct App {
    scan: Scan,
    plan: Plan,
    tab: usize,
    status: String,
    saved: bool,
    presets: Vec<launcher::Preset>,
    missions: Vec<launcher::Mission>,
    preset_i: usize,
    mission_i: usize,
    synced_preset: usize,
    mission_top: usize,
    /// Настройки пользователя (settings.json) и их копия, уже лежащая на диске.
    st: Settings,
    st_disk: Settings,
    settings_path: PathBuf,
    out: PathBuf,
    /// Писать settings.json и журнал (выключено при снимке экрана и самопроверке).
    persist: bool,
    last_save: f64,
    save_failed: bool,
    session: Option<launcher::Session>,
    launch_msg: String,
    journal: Vec<String>,
    srv_page: usize,
    /// Разобранная миссия: (шаблон, параметры).
    minfo: Option<(String, mission::MissionInfo)>,
    scen_top: usize,
    copy_i: usize,
    mallocs: Vec<String>,
    /// IPv4 этого ПК в домашней сети — подсказка для ключа -Server комплекта удалённого HC.
    host_ip: String,
}

fn window_conf() -> Conf {
    Conf { window_title: TITLE.into(), window_width: 1280, window_height: 800, high_dpi: false, window_resizable: true, ..Default::default() }
}

#[cfg(windows)]
mod win {
    #[repr(C)]
    struct SystemTime {
        year: u16,
        month: u16,
        dow: u16,
        day: u16,
        hour: u16,
        minute: u16,
        second: u16,
        ms: u16,
    }
    #[link(name = "user32")]
    extern "system" {
        fn FindWindowW(class: *const u16, title: *const u16) -> isize;
        fn SetWindowPos(h: isize, after: isize, x: i32, y: i32, cx: i32, cy: i32, flags: u32) -> i32;
    }
    #[link(name = "kernel32")]
    extern "system" {
        fn GetLocalTime(t: *mut SystemTime);
    }
    /// Убирает окно под остальные, не активируя его (снимок экрана и самопроверка).
    pub fn lower(title: &str) {
        let w: Vec<u16> = title.encode_utf16().chain(std::iter::once(0)).collect();
        unsafe {
            let h = FindWindowW(std::ptr::null(), w.as_ptr());
            if h != 0 {
                // HWND_BOTTOM = 1; SWP_NOSIZE|SWP_NOMOVE|SWP_NOACTIVATE = 0x13
                SetWindowPos(h, 1, 0, 0, 0, 0, 0x13);
            }
        }
    }
    /// Местное время для журнала.
    pub fn now() -> String {
        let mut t = SystemTime { year: 0, month: 0, dow: 0, day: 0, hour: 0, minute: 0, second: 0, ms: 0 };
        unsafe { GetLocalTime(&mut t) };
        let _ = (t.dow, t.ms);
        format!("{:04}-{:02}-{:02} {:02}:{:02}:{:02}", t.year, t.month, t.day, t.hour, t.minute, t.second)
    }
}
#[cfg(not(windows))]
mod win {
    pub fn lower(_t: &str) {}
    pub fn now() -> String {
        String::new()
    }
}

fn arg_after(flag: &str) -> Option<String> {
    let a: Vec<String> = std::env::args().collect();
    a.iter().position(|x| x == flag).and_then(|i| a.get(i + 1).cloned())
}

fn save_screenshot(path: &str) {
    let out = get_screen_data();
    if let Some(dir) = std::path::Path::new(path).parent() {
        let _ = std::fs::create_dir_all(dir);
    }
    out.export_png(path);
}

/// Строка в журнал: строка состояния, список на вкладке «Лаунчер» и файл out\journal.log.
/// Пароли сюда не передаются.
fn log(app: &mut App, msg: impl Into<String>) {
    let msg = msg.into();
    let line = format!("{}  {}", win::now(), msg);
    if app.persist {
        let _ = std::fs::create_dir_all(&app.out);
        if let Ok(mut f) = std::fs::OpenOptions::new().create(true).append(true).open(app.out.join("journal.log")) {
            use std::io::Write;
            let _ = writeln!(f, "{}", line);
        }
    }
    app.journal.push(line);
    if app.journal.len() > 200 {
        app.journal.remove(0);
    }
    app.status = msg;
    app.saved = false;
}

/// Пишет settings.json, когда настройки отличаются от лежащих на диске (не чаще раза в 0,7 с).
fn persist(app: &mut App, force: bool) {
    if !app.persist || app.st == app.st_disk {
        return;
    }
    let now = get_time();
    if !force && now - app.last_save < 0.7 {
        return;
    }
    app.last_save = now;
    match settings::save(&app.settings_path, &app.st) {
        Ok(()) => {
            app.st_disk = app.st.clone();
            app.save_failed = false;
        }
        Err(e) => {
            if !app.save_failed {
                app.save_failed = true;
                log(app, format!("Не удалось записать {}: {}", app.settings_path.display(), e));
            }
        }
    }
}

fn card(ui: &Ui, x: f32, y: f32, w: f32, title: &str, value: &str, good: Option<bool>) {
    draw_rectangle(x, y, w, 74.0, PANEL);
    let c = match good { Some(true) => OK, Some(false) => BAD, None => ACCENT };
    draw_rectangle(x, y, 4.0, 74.0, c);
    ui.text(title, x + 14.0, y + 24.0, 16, DIM);
    ui.text(value, x + 14.0, y + 56.0, 24, TXT);
}

/// Рисует всё; возвращает число нарисованных панелей (для самопроверки).
fn draw(app: &mut App, ui: &Ui) -> usize {
    clear_background(BG);
    let sw = screen_width();
    let mut panels = 0;

    // Шапка
    draw_rectangle(0.0, 0.0, sw, 80.0, PANEL);
    draw_rectangle(0.0, 78.0, sw, 2.0, ACCENT);
    ui.text("A3 OPTIMIZER 2 · СЕРВЕР, HEADLESS-КЛИЕНТЫ, СЦЕНАРИЙ", 24.0, 36.0, 26, ACCENT);
    let hw = format!(
        "{}  ·  {} потоков  ·  {:.0} ГБ ОЗУ  ·  {}",
        app.scan.rpt.as_ref().map(|r| r.cpu_name.trim().to_string()).filter(|s| !s.is_empty()).unwrap_or_else(|| "ЦП".into()),
        app.plan.layout.threads,
        app.scan.ram_gb,
        app.scan.rpt.as_ref().map(|r| r.gpu_name.clone()).filter(|s| !s.is_empty()).unwrap_or_else(|| "видеокарта: нет данных".into())
    );
    ui.text(&hw, 24.0, 64.0, 16, DIM);
    panels += 1;

    // Вкладки
    for (i, t) in TABS.iter().enumerate() {
        if ui.button_s(&format!("{} {}", i + 1, t), 24.0 + i as f32 * 112.0, 94.0, 106.0, 38.0, app.tab == i, 16) {
            app.tab = i;
        }
    }
    if ui.button_s("S  Сохранить файлы", sw - 224.0, 94.0, 200.0, 38.0, false, 16) {
        save(app);
    }
    panels += 1;

    let x = 24.0;
    let y = 152.0;
    let w = sw - 48.0;
    match app.tab {
        0 => launcher_tab(app, ui, x, y, w),
        1 => hc_tab(app, ui, x, y, w),
        2 => server_tab(app, ui, x, y, w),
        3 => scenario_tab(app, ui, x, y, w),
        4 => overview(app, ui, x, y, w),
        5 => launch(app, ui, x, y, w),
        6 => graphics(app, ui, x, y, w),
        7 => cores(app, ui, x, y, w),
        _ => perf_log(app, ui, x, y, w),
    }
    panels += 1;

    // Строка состояния
    let sh = screen_height();
    draw_rectangle(0.0, sh - 34.0, sw, 34.0, PANEL);
    let hint = "1–9 вкладки · S файлы в out · настройки в settings.json · файлы игры не изменяются";
    let hint_w = ui.width(hint, 15);
    ui.text(&ui.fit(&app.status, sw - hint_w - 80.0, 16), 24.0, sh - 11.0, 16, if app.saved { OK } else { DIM });
    ui.text(hint, sw - hint_w - 24.0, sh - 11.0, 15, DIM);
    panels += 1;
    panels
}

/// Разбирает выбранную миссию, если она ещё не разобрана или выбор сменился.
fn ensure_minfo(app: &mut App) {
    let t = app.missions.get(app.mission_i).map(|m| m.template.clone()).unwrap_or_default();
    if app.minfo.as_ref().map(|(k, _)| *k != t).unwrap_or(true) {
        let info = match (&app.scan.game_dir, t.is_empty()) {
            (Some(g), false) => mission::load_template(g, &t),
            _ => mission::MissionInfo { warnings: vec!["миссия не выбрана или папка Arma 3 не найдена".into()], ..Default::default() },
        };
        app.minfo = Some((t, info));
        app.scen_top = 0;
    }
}

/// Пишет аддон-балансир, server.cfg, basic.cfg и профиль сервера в папку out, затем строит
/// список процессов. С `dry` ничего не запускается.
fn prepare_launch(app: &mut App, dry: bool) -> Result<Vec<launcher::Spec>, String> {
    let game = app.scan.game_dir.clone().ok_or("папка Arma 3 не найдена")?;
    let preset = app.presets.get(app.preset_i).cloned().ok_or("пресеты лаунчера не найдены")?;
    if preset.mods.is_empty() {
        return Err("в пресете нет найденных модов".into());
    }
    app.st.normalize();
    let out = app.out.clone();
    pbo::write_balancer(&out, &hc::weights(&app.st.slots)).map_err(|e| format!("аддон: {}", e))?;
    let mission = app.missions.get(app.mission_i).cloned();
    // Оба режима поднимают свой локальный сервер (хост из меню игры выкидывает HC).
    let template = if app.st.mode == Mode::Dedicated { Some(mission.as_ref().ok_or("нет сценария для сервера")?.template.clone()) } else { None };
    let params: Vec<(String, String)> = match &template {
        Some(t) => {
            ensure_minfo(app);
            app.minfo.as_ref().map(|(_, info)| mission::resolved(info, app.st.mission_params.get(t))).unwrap_or_default()
        }
        None => Vec::new(),
    };
    let dir = out.join("launcher");
    std::fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
    let mcfg = template.as_deref().map(|t| server::MissionCfg { template: t, params: &params });
    let cfg_text = server::server_cfg(&app.st.server, &app.st.slots, &launcher::admins_from(&game), mcfg.as_ref());
    std::fs::write(dir.join("server.cfg"), cfg_text).map_err(|e| e.to_string())?;
    if app.st.server.basic.enabled {
        std::fs::write(dir.join("basic.cfg"), server::basic_cfg(&app.st.server.basic)).map_err(|e| e.to_string())?;
    }
    if app.st.server.difficulty.write_profile {
        // Профиль сервера: -profiles=out\profiles\server и -name=server.
        let pdir = out.join("profiles").join("server").join("Users").join("server");
        std::fs::create_dir_all(&pdir).map_err(|e| e.to_string())?;
        let pf = pdir.join("server.Arma3Profile");
        let old = std::fs::read_to_string(&pf).unwrap_or_default();
        let new = server::merge_profile(&old, &server::difficulty_block(&app.st.server.difficulty));
        if new != old {
            std::fs::write(&pf, new).map_err(|e| e.to_string())?;
        }
    }
    let specs = launcher::plan(&game, &out, &preset, mission.as_ref(), &app.st, app.plan.layout.threads);
    let text: String = specs.iter().map(launcher::describe).collect();
    let name = if app.st.mode == Mode::Dedicated { "plan_dedicated.txt" } else { "plan_host.txt" };
    let _ = std::fs::write(dir.join(name), text);
    if !dry {
        let spaced = specs.iter().flat_map(|s| s.args.iter()).any(|a| ["-config=", "-cfg=", "-profiles=", "-serverMod="].iter().any(|p| a.starts_with(p)) && a.contains(' '));
        if spaced {
            log(app, "Внимание: в пути к папке out есть пробел и у него нет короткого имени — сервер может не прочитать server.cfg.");
        }
        // Эту папку сервер создаёт, только когда работает BattlEye, то есть когда он не прочитал наш server.cfg.
        if !app.st.server.battleye {
            let _ = std::fs::remove_dir_all(out.join("profiles").join("server").join("BattlEye"));
        }
        app.session = Some(launcher::Session::start(specs.clone(), app.st.mode, app.st.server.port, !app.st.server.battleye, get_time()));
        let local: Vec<String> = hc::local(&app.st.slots).iter().map(|s| s.name.clone()).collect();
        let remote: Vec<String> = hc::remote(&app.st.slots).iter().map(|s| format!("{} {}", s.name, s.ip)).collect();
        log(
            app,
            format!(
                "Запуск: порт {}, локальные HC: {}; удалённые HC: {}; миссия: {}; параметров миссии: {}",
                app.st.server.port,
                if local.is_empty() { "нет".to_string() } else { local.join(", ") },
                if remote.is_empty() { "нет".to_string() } else { remote.join(", ") },
                template.as_deref().unwrap_or("выбор в лобби"),
                params.len()
            ),
        );
    }
    Ok(specs)
}

fn launcher_tab(app: &mut App, ui: &Ui, x: f32, y: f32, w: f32) {
    let lw = 560.0;
    let running = app.session.is_some();
    // Пресет
    draw_rectangle(x, y, lw, 86.0, PANEL);
    ui.text("Пресет модов (из официального лаунчера)", x + 14.0, y + 22.0, 16, DIM);
    if ui.button("<", x + 14.0, y + 34.0, 34.0, 34.0, false) && !running && !app.presets.is_empty() {
        app.preset_i = (app.preset_i + app.presets.len() - 1) % app.presets.len();
    }
    if ui.button(">", x + lw - 48.0, y + 34.0, 34.0, 34.0, false) && !running && !app.presets.is_empty() {
        app.preset_i = (app.preset_i + 1) % app.presets.len();
    }
    if app.preset_i != app.synced_preset {
        sync_mission(app);
    }
    match app.presets.get(app.preset_i) {
        Some(p) => {
            ui.text(&ui.fit(&p.name, lw - 130.0, 20), x + 60.0, y + 52.0, 20, TXT);
            let info = format!("модов {} · не найдено {}{}", p.mods.len(), p.missing.len(), if p.dlc.is_empty() { String::new() } else { format!(" · DLC {}", p.dlc.join(",")) });
            ui.text(&info, x + 60.0, y + 76.0, 15, if p.missing.is_empty() { OK } else { BAD });
        }
        None => ui.text("Пресеты лаунчера не найдены", x + 60.0, y + 56.0, 18, BAD),
    }

    // Режим
    let my = y + 100.0;
    ui.text("Как играть", x, my + 4.0, 16, DIM);
    let half = (lw - 10.0) / 2.0;
    if ui.button("Хост: сценарий в игре", x, my + 14.0, half, 34.0, app.st.mode == Mode::HostInGame) && !running {
        app.st.mode = Mode::HostInGame;
    }
    if ui.button("Сервер: сценарий сразу", x + half + 10.0, my + 14.0, half, 34.0, app.st.mode == Mode::Dedicated) && !running {
        app.st.mode = Mode::Dedicated;
    }

    // Сценарий
    let sy = my + 64.0;
    let rows = 7usize;
    draw_rectangle(x, sy, lw, 30.0 + rows as f32 * 28.0, PANEL);
    if app.st.mode == Mode::HostInGame {
        ui.text("Сценарий", x + 14.0, sy + 22.0, 16, DIM);
        let y2 = ui.wrap("Лаунчер сам поднимает хост в фоне (сервер на своих ядрах) и подключает к нему игру и HC. Вы попадаете на экран выбора сценария и выбираете миссию, как при обычном хосте, а HC займут слоты Headless Client.", x + 14.0, sy + 52.0, lw - 28.0, 16, TXT);
        ui.wrap("Почему не хост из меню игры: такой хост выкидывает второй вход с того же Steam-аккаунта («failed Steam checks: Invalid ticket» в журнале HC), а сервер со списком headlessClients пускает HC. Параметры со вкладки «Сценарий» в этом режиме не применяются.", x + 14.0, y2 + 8.0, lw - 28.0, 15, DIM);
    } else {
        ui.text("Сценарий для сервера ([HC] = есть слот HC)", x + 14.0, sy + 22.0, 16, DIM);
        mission_list(app, ui, x, sy, lw, rows, !running);
    }

    // Опции
    let oy = sy + 40.0 + rows as f32 * 28.0;
    let third = (lw - 20.0) / 3.0;
    let (nl, nr) = (hc::local(&app.st.slots).len(), hc::remote(&app.st.slots).len());
    if ui.button_s(&format!("HC: {} здесь + {} удал. ›", nl, nr), x, oy, third, 34.0, nl + nr > 0, 16) {
        app.tab = 1;
    }
    if ui.button_s(&format!("Ядра: {}", if app.st.split_cores { "разделить" } else { "общие" }), x + third + 10.0, oy, third, 34.0, app.st.split_cores, 16) && !running {
        app.st.split_cores = !app.st.split_cores;
    }
    if ui.button_s(&format!("Балансир ИИ: {}", if app.st.balancer { "вкл" } else { "выкл" }), x + 2.0 * (third + 10.0), oy, third, 34.0, app.st.balancer, 16) && !running {
        app.st.balancer = !app.st.balancer;
    }

    // Кнопки запуска
    let by = oy + 50.0;
    if !running {
        if ui.button("ЗАПУСК", x, by, lw, 54.0, true) {
            match prepare_launch(app, false) {
                Ok(s) => app.launch_msg = format!("Запущено. Процессов в плане: {}.", s.len()),
                Err(e) => {
                    app.launch_msg = format!("Не запущено: {}", e);
                    log(app, format!("Запуск не удался: {}", e));
                }
            }
        }
    } else {
        let now = get_time();
        let bw = (lw - 20.0) / 3.0;
        if ui.button("Перезапустить HC", x, by, bw, 54.0, false) {
            if let Some(s) = app.session.as_mut() {
                s.restart_hcs(now);
            }
            log(app, "Локальные HC перезапущены.");
        }
        if ui.button("Остановить HC", x + bw + 10.0, by, bw, 54.0, false) {
            if let Some(s) = app.session.as_mut() {
                s.stop_hcs();
            }
            log(app, "Локальные HC остановлены.");
        }
        if ui.button("Остановить всё", x + 2.0 * (bw + 10.0), by, bw, 54.0, false) {
            if let Some(s) = app.session.as_mut() {
                s.stop_all();
            }
            app.session = None;
            log(app, "Сервер, игра и локальные HC остановлены.");
        }
    }
    ui.text(&ui.fit(&app.launch_msg, lw, 16), x, by + 76.0, 16, DIM);
    // Журнал: последние строки
    let sh = screen_height();
    let mut jy = by + 100.0;
    for line in app.journal.iter().rev().take(4) {
        if jy > sh - 44.0 {
            break;
        }
        ui.text(&ui.fit(line, lw, 13), x, jy, 13, DIM);
        jy += 17.0;
    }

    // Правая колонка: процессы
    let rx = x + lw + 24.0;
    let rw = w - lw - 24.0;
    draw_rectangle(rx, y, rw, (sh - 46.0 - y).max(560.0), PANEL);
    ui.text("Процессы", rx + 16.0, y + 28.0, 20, ACCENT);
    let preview: Vec<launcher::Spec> = match (&app.session, app.scan.game_dir.as_ref(), app.presets.get(app.preset_i)) {
        (None, Some(g), Some(p)) => launcher::plan(g, &app.out, p, app.missions.get(app.mission_i), &app.st, app.plan.layout.threads),
        _ => Vec::new(),
    };
    let mut ry = y + 44.0;
    let now = get_time();
    let port = app.st.server.port;
    // (роль, состояние, цвет, маска, последняя строка журнала HC, это HC)
    let rows: Vec<(String, String, Color, u64, Option<String>, bool)> = if let Some(s) = &app.session {
        s.procs
            .iter()
            .map(|p| {
                let (st, c) = match &p.state {
                    launcher::PState::Waiting => (format!("старт через {:.0} с", (p.spec.wait_for_host.unwrap_or(0.0) - (now - s.t0)).max(0.0)), BLUE),
                    launcher::PState::Running(c) => {
                        let phase = match p.log.as_ref().map(|l| l.0) {
                            Some(launcher::HcLog::InMission) => " · в миссии, забирает ИИ",
                            Some(launcher::HcLog::Loading) => " · загружает моды / подключается",
                            _ => "",
                        };
                        let up = if p.spec.wait_for_host.is_none() && s.host_seen.is_some() { format!(" · порт {} открыт", s.port) } else { String::new() };
                        (format!("работает · pid {} · {:.0} с{}{}", c.id(), now - p.started.unwrap_or(now), phase, up), OK)
                    }
                    launcher::PState::Exited(m) if p.retry_at.is_some() => (format!("{} · повтор через {:.0} с (попытка {})", m, (p.retry_at.unwrap() - now).max(0.0), p.attempts + 1), BLUE),
                    launcher::PState::Exited(m) => (m.clone(), if m.contains("Steam") || m.contains("выкинут") { BAD } else { DIM }),
                    launcher::PState::Failed(e) => (format!("ошибка: {}", e), BAD),
                };
                (p.spec.role.clone(), st, c, p.spec.mask, p.log.as_ref().map(|l| l.1.clone()), p.spec.is_hc)
            })
            .collect()
    } else {
        preview
            .iter()
            .map(|s| (s.role.clone(), match s.wait_for_host { Some(d) => format!("запустится через {:.0} с после старта", d), None => "запустится сразу".into() }, DIM, s.mask, None, s.is_hc))
            .collect()
    };
    let remote: Vec<hc::Slot> = hc::remote(&app.st.slots).into_iter().cloned().collect();
    let compact = rows.len() + remote.len() > 5;
    let (rh, step) = if compact { (58.0, 64.0) } else { (74.0, 82.0) };
    for (role, st, c, mask, tail, is_hc) in rows {
        draw_rectangle(rx + 12.0, ry, rw - 24.0, rh, PANEL2);
        draw_rectangle(rx + 12.0, ry, 4.0, rh, c);
        let title = if is_hc { format!("{} · локальный HC · вес {}", role, app.st.slots.iter().find(|s| s.name == role).map(|s| s.weight).unwrap_or(1)) } else { role.clone() };
        ui.text(&title, rx + 26.0, ry + 22.0, 18, TXT);
        let ms = if mask == !0u64 { "все ядра".to_string() } else { format!("ядра {} · маска {:X}", hc::cores_text(mask, app.plan.layout.threads), mask) };
        ui.text(&ms, rx + rw - ui.width(&ms, 15) - 26.0, ry + 22.0, 15, DIM);
        ui.text(&ui.fit(&st, rw - 60.0, 16), rx + 26.0, ry + 42.0, 16, c);
        if is_hc && !compact {
            let tail = tail.unwrap_or_else(|| "последняя строка журнала HC появится после запуска".into());
            ui.text(&ui.fit(&tail, rw - 60.0, 13), rx + 26.0, ry + 64.0, 13, DIM);
        }
        ry += step;
    }
    for s in &remote {
        draw_rectangle(rx + 12.0, ry, rw - 24.0, 46.0, PANEL2);
        draw_rectangle(rx + 12.0, ry, 4.0, 46.0, BLUE);
        ui.text(&format!("{} · удалённый HC · {} · вес {}", s.name, s.ip, s.weight), rx + 26.0, ry + 20.0, 17, TXT);
        ui.text(&ui.fit(&format!("подключается сам с той машины: Start-HC.cmd, имя {}, порт {}{}", s.name, port, if s.note.is_empty() { String::new() } else { format!(" · {}", s.note) }), rw - 60.0, 14), rx + 26.0, ry + 38.0, 14, DIM);
        ry += 52.0;
    }
    if app.session.as_ref().map(|s| s.config_ignored).unwrap_or(false) {
        ry = ui.wrap("Сервер запустился без настроек лаунчера (включился BattlEye) — HC и игру он не пустит. Нажмите «Остановить всё» и пришлите журнал сервера из папки out\\profiles\\server.", rx + 16.0, ry + 18.0, rw - 32.0, 16, BAD);
    }
    for p in hc::problems(&app.st.slots) {
        ry = ui.wrap(&p, rx + 16.0, ry + 16.0, rw - 32.0, 14, BAD) - 12.0;
    }
    let note_y = (ry + 22.0).max(y + 400.0).min(sh - 110.0);
    ui.wrap(
        "Балансир ИИ — маленький серверный аддон (собирается лаунчером в папке out). Раз в 20 с он передаёт группы ИИ старше 30 с с сервера на HC с учётом весов; если HC отвалился, его группы возвращаются серверу и раздаются оставшимся. Не трогает группы игроков и БПЛА; в Antistasi выключается сам — там свой перенос на HC.",
        rx + 16.0, note_y, rw - 32.0, 14, DIM,
    );
}

/// Список миссий с прокруткой (общий для вкладок «Лаунчер» и «Сценарий»). Строки начинаются с y + 32.
fn mission_list(app: &mut App, ui: &Ui, x: f32, y: f32, w: f32, rows: usize, can_pick: bool) {
    let n = app.missions.len();
    let max_top = n.saturating_sub(rows);
    if ui.button_s("↑", x + w - 80.0, y + 4.0, 30.0, 24.0, false, 16) {
        app.mission_top = app.mission_top.saturating_sub(1);
    }
    if ui.button_s("↓", x + w - 44.0, y + 4.0, 30.0, 24.0, false, 16) {
        app.mission_top += 1;
    }
    let d = ui.scroll_in(x, y, w, 32.0 + rows as f32 * 28.0);
    if d < 0 {
        app.mission_top = app.mission_top.saturating_sub(2);
    } else if d > 0 {
        app.mission_top += 2;
    }
    app.mission_top = app.mission_top.min(max_top);
    for k in app.mission_top..(app.mission_top + rows).min(n) {
        let ry = y + 32.0 + (k - app.mission_top) as f32 * 28.0;
        let sel = k == app.mission_i;
        if sel {
            draw_rectangle(x + 6.0, ry, w - 12.0, 26.0, PANEL2);
        }
        if can_pick && ui.clicked() && ui.hover(x, ry, w, 26.0) {
            app.mission_i = k;
        }
        let m = &app.missions[k];
        let label = format!("{} {}{}", if m.has_hc { "[HC]" } else { "     " }, m.template, if m.from_mod { "  (из мода, server.cfg)" } else { "" });
        ui.text(&ui.fit(&label, w - 28.0, 16), x + 14.0, ry + 19.0, 16, if sel { ACCENT } else if m.has_hc { TXT } else { DIM });
    }
}

fn hc_tab(app: &mut App, ui: &Ui, x: f32, y: f32, w: f32) {
    ui.text("Слоты headless-клиентов", x, y + 16.0, 20, ACCENT);
    ui.text(&ui.fit("«Этот ПК» — HC запускает лаунчер. «Другая машина» — HC подключается сам, сервер пускает его по IPv4.", w - 290.0, 14), x + 280.0, y + 15.0, 14, DIM);
    let cols: [(f32, &str); 8] = [(14.0, "Вкл"), (56.0, "Имя (-name)"), (180.0, "Где работает"), (324.0, "IPv4 удалённой машины"), (528.0, "Вес 1–10"), (672.0, "Программа"), (836.0, "Лимит FPS"), (930.0, "Заметка")];
    let hy = y + 28.0;
    draw_rectangle(x, hy, w, 26.0, PANEL2);
    for (cx, t) in cols {
        ui.text(t, x + cx, hy + 18.0, 14, DIM);
    }
    let shown = app.st.slots_shown.clamp(1, hc::MAX_SLOTS);
    let names: Vec<String> = app.st.slots.iter().map(|s| s.name.to_lowercase()).collect();
    let mut yy = hy + 30.0;
    for i in 0..shown.min(app.st.slots.len()) {
        let s = &mut app.st.slots[i];
        draw_rectangle(x, yy, w, 46.0, if i % 2 == 0 { PANEL } else { BG });
        draw_rectangle(x, yy, 4.0, 46.0, if !s.enabled { LINE } else if s.kind == Kind::Local { OK } else { BLUE });
        let (fy, fh) = (yy + 7.0, 32.0);
        ui.checkbox(&mut s.enabled, x + 14.0, fy, fh, None);
        let dup = names.iter().enumerate().any(|(k, n)| k != i && *n == s.name.to_lowercase());
        ui.text_field(ui::id(&format!("slot{}.name", i)), &mut s.name, x + 56.0, fy, 110.0, fh, &Field { max_len: 12, filter: ui::name_char, bad: dup || !hc::valid_name(&s.name), ..Default::default() });
        if ui.button_s(if s.kind == Kind::Local { "этот ПК" } else { "другая машина" }, x + 180.0, fy, 130.0, fh, false, 15) {
            s.kind = if s.kind == Kind::Local { Kind::Remote } else { Kind::Local };
        }
        if s.kind == Kind::Remote {
            let bad = s.enabled && !hc::valid_ip(&s.ip);
            ui.text_field(ui::id(&format!("slot{}.ip", i)), &mut s.ip, x + 324.0, fy, 190.0, fh, &Field { max_len: 15, filter: ui::ip_char, placeholder: "например 192.168.1.90", bad, ..Default::default() });
        } else {
            ui.text("127.0.0.1 — локально", x + 332.0, fy + 21.0, 15, DIM);
        }
        let d = ui.cycle(&s.weight.to_string(), x + 528.0, fy, 130.0, fh, false);
        if d != 0 {
            s.weight = ((s.weight as i32 - 1 + d).rem_euclid(10) + 1) as u32;
        }
        if ui.button_s(if s.exe == ExeKind::Server { "серверный exe" } else { "игровой exe" }, x + 672.0, fy, 150.0, fh, false, 15) {
            s.exe = if s.exe == ExeKind::Server { ExeKind::Game } else { ExeKind::Server };
        }
        ui.num_field(ui::id(&format!("slot{}.fps", i)), &mut s.limit_fps, 0u32, 1000u32, x + 836.0, fy, 80.0, fh);
        ui.text_field(ui::id(&format!("slot{}.note", i)), &mut s.note, x + 930.0, fy, w - 944.0, fh, &Field { max_len: 40, placeholder: "что это за машина", ..Default::default() });
        yy += 50.0;
    }
    if shown < hc::MAX_SLOTS && ui.button_s("+ слот", x, yy + 2.0, 110.0, 28.0, false, 15) {
        app.st.slots_shown = shown + 1;
    }
    if shown > 1 && ui.button_s("− слот", x + 118.0, yy + 2.0, 110.0, 28.0, false, 15) {
        app.st.slots[shown - 1].enabled = false;
        app.st.slots_shown = shown - 1;
    }
    ui.text(&ui.fit("Вес — доля ИИ относительно других HC. Программа: игровой exe — как HC01 раньше; серверный — без окна и видеокарты. Лимит FPS: 0 — без ключа.", w - 250.0, 13), x + 240.0, yy + 21.0, 13, DIM);

    // Что получится
    let py = yy + 40.0;
    let sh = screen_height();
    draw_rectangle(x, py, w, (sh - 46.0 - py).max(60.0), PANEL);
    ui.text("Что получится при запуске", x + 16.0, py + 26.0, 18, ACCENT);
    let threads = app.plan.layout.threads;
    let lay = hc::layout(threads, &app.st.slots, app.st.split_cores);
    let cores = |m: u64| if m == !0u64 { "все ядра".to_string() } else { format!("ядра {} (маска {:X})", hc::cores_text(m, threads), m) };
    let mut ly = py + 50.0;
    let line = |ui: &Ui, s: &str, ly: &mut f32, c: Color| {
        *ly = ui.wrap(s, x + 16.0, *ly, w - 32.0, 15, c) + 4.0;
    };
    line(ui, &format!("Игра: {} · Сервер: {}{}", cores(lay.game), cores(lay.server), if app.st.split_cores { "" } else { " — разделение ядер выключено на вкладке «Лаунчер»" }), &mut ly, TXT);
    let port = app.st.server.port;
    let host_ip = if app.host_ip.is_empty() { "<IPv4 этого ПК>".to_string() } else { app.host_ip.clone() };
    for s in app.st.slots.iter().filter(|s| s.enabled) {
        let share = hc::share(&app.st.slots, &s.name);
        let exe = if s.exe == ExeKind::Server { "arma3server_x64.exe" } else { "arma3_x64.exe" };
        let fps = if s.limit_fps == 0 { "без лимита FPS".to_string() } else { format!("лимит {} FPS", s.limit_fps) };
        match s.kind {
            Kind::Local => {
                let m = lay.hc.iter().find(|(n, _)| *n == s.name).map(|(_, m)| *m).unwrap_or(!0);
                line(ui, &format!("{} — этот ПК · {} · вес {} → около {:.0} % ИИ · {} · {}", s.name, cores(m), s.weight, share, exe, fps), &mut ly, OK);
            }
            Kind::Remote if hc::valid_ip(&s.ip) => {
                line(
                    ui,
                    &format!(
                        "{} — {} · вес {} → около {:.0} % ИИ. Ждём подключения с той машины. Комплект: Send-HC-Kit.cmd -Name {} -Server {} -Port {} -Exe {} -LimitFps {}",
                        s.name,
                        s.ip,
                        s.weight,
                        share,
                        s.name,
                        host_ip,
                        port,
                        if s.exe == ExeKind::Server { "server" } else { "game" },
                        if s.limit_fps == 0 { 100 } else { s.limit_fps }
                    ),
                    &mut ly,
                    BLUE,
                );
            }
            Kind::Remote => {}
        }
    }
    line(ui, &format!("server.cfg: headlessClients[] = {{{}}}", hc::whitelist(&app.st.slots).join(", ")), &mut ly, DIM);
    for p in hc::problems(&app.st.slots) {
        line(ui, &p, &mut ly, BAD);
    }
    if hc::local(&app.st.slots).len() >= 3 {
        line(ui, "Три и больше локальных HC на 6 ядрах — тесно: игре остаётся два ядра, серверу одно. Лишние HC лучше держать на других машинах.", &mut ly, ACCENT);
    }
    line(
        ui,
        "Имена: у каждого HC своё имя. Удалённая машина должна запускаться с именем своего слота — по имени балансир берёт вес, оно же видно миссии в A3OPT_hcState. Если HC отвалится, его группы вернутся серверу и будут розданы оставшимся.",
        &mut ly,
        DIM,
    );
}

/// Строки формы: подпись слева, место под элемент управления, подсказка справа.
struct Rows<'a> {
    ui: &'a Ui,
    x: f32,
    y: f32,
    w: f32,
    lw: f32,
    cw: f32,
    h: f32,
    n: usize,
}

impl Rows<'_> {
    /// Рисует полосу, подпись и подсказку; возвращает прямоугольник для элемента управления.
    fn next(&mut self, label: &str, hint: &str) -> (f32, f32, f32, f32) {
        draw_rectangle(self.x, self.y, self.w, self.h - 2.0, if self.n % 2 == 0 { PANEL } else { BG });
        self.ui.text(&self.ui.fit(label, self.lw - 20.0, 16), self.x + 12.0, self.y + self.h / 2.0 + 4.0, 16, TXT);
        let hx = self.x + self.lw + self.cw + 18.0;
        self.ui.wrap_n(hint, hx, self.y + 15.0, self.x + self.w - hx - 10.0, 13, DIM, 2);
        let r = (self.x + self.lw, self.y + 4.0, self.cw, self.h - 10.0);
        self.y += self.h;
        self.n += 1;
        r
    }
}

fn server_tab(app: &mut App, ui: &Ui, x: f32, y: f32, w: f32) {
    for (i, t) in SRV_PAGES.iter().enumerate() {
        if ui.button_s(t, x + i as f32 * 208.0, y, 200.0, 34.0, app.srv_page == i, 16) {
            app.srv_page = i;
        }
    }
    ui.text("Применяется при следующем запуске. Сохраняется в settings.json.", x + 850.0, y + 22.0, 13, DIM);
    let y0 = y + 44.0;
    match app.srv_page {
        0 => srv_main(app, ui, x, y0, w),
        1 => srv_net(app, ui, x, y0, w),
        2 => srv_keys(app, ui, x, y0, w),
        _ => srv_difficulty(app, ui, x, y0, w),
    }
}

fn srv_main(app: &mut App, ui: &Ui, x: f32, y: f32, w: f32) {
    let s = &mut app.st.server;
    let mut r = Rows { ui, x, y, w, lw: 250.0, cw: 260.0, h: 42.0, n: 0 };
    let (fx, fy, fw, fh) = r.next("Название сервера (hostname)", "Видно в списке серверов и в лобби. На игру не влияет.");
    ui.text_field(ui::id("srv.hostname"), &mut s.hostname, fx, fy, fw, fh, &Field { max_len: 60, ..Default::default() });
    let (fx, fy, _, fh) = r.next("Порт", "Порт игры (UDP); сервер занимает и три следующих. Меняйте, если 2302 занят другим сервером. Тот же порт нужен удалённым HC (ключ -Port комплекта).");
    ui.num_field(ui::id("srv.port"), &mut s.port, 1024u16, 65535u16, fx, fy, 110.0, fh);
    let (fx, fy, fw, fh) = r.next("Пароль сервера (password)", "Пароль входа. Пусто — без пароля, для домашней сети. Игра и локальные HC получают его сами; удалённому HC: Start-HC.cmd -Password …");
    ui.text_field(ui::id("srv.password"), &mut s.password, fx, fy, fw, fh, &Field { secret: true, max_len: 40, placeholder: "пусто — без пароля", ..Default::default() });
    let (fx, fy, fw, fh) = r.next("Пароль администратора", "Для #login в чате игры. Пусто — админы только из admins[] вашего server.cfg в папке игры.");
    ui.text_field(ui::id("srv.passwordAdmin"), &mut s.password_admin, fx, fy, fw, fh, &Field { secret: true, max_len: 40, placeholder: "пусто — не задан", ..Default::default() });
    let (fx, fy, _, fh) = r.next("Мест на сервере (maxPlayers)", "Сколько клиентов пустит сервер. Если HC не могут зайти при полном сервере — прибавьте их число.");
    ui.num_field(ui::id("srv.maxPlayers"), &mut s.max_players, 1u32, 256u32, fx, fy, 110.0, fh);
    let (fx, fy, fw, fh) = r.next("Проверка подписей (verifySignatures)", "0 — для своих и неподписанных модов (ваш случай). 2 — для открытого сервера: клиент с неподписанным или изменённым модом получает кик.");
    if ui.cycle(if s.verify_signatures == 0 { "0 — не проверять" } else { "2 — проверять" }, fx, fy, fw, fh, false) != 0 {
        s.verify_signatures = if s.verify_signatures == 0 { 2 } else { 0 };
    }
    let (fx, fy, _, fh) = r.next("BattlEye", "Античит. Лаунчер запускает arma3_x64.exe без BattlEye, поэтому при «вкл» сервер выкинет и игру, и HC. Включать только для отдельного публичного сервера.");
    ui.checkbox(&mut s.battleye, fx, fy, fh, Some(("вкл", "выкл")));
    let (fx, fy, _, fh) = r.next("Постоянная миссия (persistent)", "Миссия продолжает идти, когда вышел последний игрок, и HC не теряют ИИ. Действует в режиме «Сервер: сценарий сразу»; нужна для -autoInit.");
    ui.checkbox(&mut s.persistent, fx, fy, fh, Some(("вкл", "выкл")));
    let (fx, fy, _, fh) = r.next("Удалённые HC в localClient[]", "Вкл — удалённым HC канал без ограничений (домашняя сеть). Выкл — если HC подключается через интернет или Tailscale.");
    ui.checkbox(&mut s.remote_hc_local_client, fx, fy, fh, Some(("вкл", "выкл")));
    ui.wrap(
        "Не меняются отсюда: headlessClients[] (строится из слотов на вкладке «HC»), admins[] (копируется из server.cfg в папке игры), allowedFilePatching = 2, kickDuplicate = 0. Готовый файл: out\\launcher\\server.cfg.",
        x, r.y + 22.0, w, 14, DIM,
    );
}

fn srv_net(app: &mut App, ui: &Ui, x: f32, y: f32, w: f32) {
    use server::BasicCfg;
    let (is_lan, is_net) = (app.st.server.basic.same_values(&BasicCfg::lan()), app.st.server.basic.same_values(&BasicCfg::internet()));
    let enabled = app.st.server.basic.enabled;
    if ui.button_s("LAN (быстро)", x, y, 200.0, 34.0, is_lan, 16) {
        app.st.server.basic = BasicCfg { enabled, ..BasicCfg::lan() };
        app.st.server.remote_hc_local_client = true;
        log(app, "Сеть: пресет «LAN (быстро)».");
    }
    if ui.button_s("Интернет/Tailscale (осторожно)", x + 208.0, y, 290.0, 34.0, is_net, 16) {
        app.st.server.basic = BasicCfg { enabled, ..BasicCfg::internet() };
        app.st.server.remote_hc_local_client = false;
        log(app, "Сеть: пресет «Интернет/Tailscale (осторожно)».");
    }
    let b = &mut app.st.server.basic;
    ui.checkbox(&mut b.enabled, x + 516.0, y + 1.0, 32.0, None);
    ui.text("писать basic.cfg (выкл — сеть на умолчаниях движка)", x + 548.0, y + 22.0, 15, if b.enabled { TXT } else { DIM });
    ui.wrap_n(
        "LAN — все машины дома в одной сети. Интернет/Tailscale — HC или игроки далеко: меньше поток, пакет 1200 байт, удалённые HC убираются из localClient[].",
        x + 930.0, y + 12.0, w - 930.0, 12, DIM, 2,
    );
    let mut r = Rows { ui, x, y: y + 44.0, w, lw: 230.0, cw: 170.0, h: 42.0, n: 0 };
    let (fx, fy, fw, fh) = r.next("MaxMsgSend", "Сколько сообщений сервер шлёт клиенту за кадр. Больше — плавнее ИИ с HC, но нужен быстрый канал. 128 — умолчание движка, 1024 — LAN с HC, 256 — интернет.");
    ui.num_field(ui::id("net.msg"), &mut b.max_msg_send, 16u32, 4096u32, fx, fy, fw, fh);
    let (fx, fy, fw, fh) = r.next("MaxSizeGuaranteed", "Размер гарантированного пакета, байт (важные события). 512 — умолчание; менять редко. Должен быть заметно меньше maxPacketSize.");
    ui.num_field(ui::id("net.guar"), &mut b.max_size_guaranteed, 64u32, 1300u32, fx, fy, fw, fh);
    let (fx, fy, fw, fh) = r.next("MaxSizeNonguaranteed", "Размер негарантированного пакета, байт (позиции юнитов). 256 — умолчание. Больше — реже мелкие пакеты, но выше цена потери.");
    ui.num_field(ui::id("net.nonguar"), &mut b.max_size_nonguaranteed, 64u32, 1300u32, fx, fy, fw, fh);
    let (fx, fy, fw, fh) = r.next("MinBandwidth, бит/с", "Поток, который сервер считает доступным всегда. Завышать нельзя: на слабом канале начнутся потери. LAN — 5 000 000, интернет — 131 072 (умолчание).");
    ui.num_field(ui::id("net.minbw"), &mut b.min_bandwidth, 8_192u64, 10_000_000_000u64, fx, fy, fw, fh);
    let (fx, fy, fw, fh) = r.next("MaxBandwidth, бит/с", "Потолок потока на одного клиента. Уменьшайте, если сервер забивает канал (интернет, Wi-Fi). Должен быть не меньше MinBandwidth.");
    ui.num_field(ui::id("net.maxbw"), &mut b.max_bandwidth, 8_192u64, 100_000_000_000u64, fx, fy, fw, fh);
    let (fx, fy, fw, fh) = r.next("MinErrorToSend", "Насколько должна разойтись позиция далёкого юнита, чтобы её переслать. Меньше — точнее вдали и больше трафика. 0.001 — умолчание.");
    ui.num_field(ui::id("net.err"), &mut b.min_error_to_send, 0.0001f64, 1.0f64, fx, fy, fw, fh);
    let (fx, fy, fw, fh) = r.next("MinErrorToSendNear", "То же для ближних юнитов. 0.01 — умолчание; 0.02 — экономнее для слабого канала, движения рядом чуть грубее.");
    ui.num_field(ui::id("net.errnear"), &mut b.min_error_to_send_near, 0.0001f64, 1.0f64, fx, fy, fw, fh);
    let (fx, fy, fw, fh) = r.next("MaxCustomFileSize, байт", "Предел размера своих файлов игрока (лицо, эмблема отряда). Больше — кик при входе. 0 — запретить свои файлы.");
    ui.num_field(ui::id("net.custom"), &mut b.max_custom_file_size, 0u32, 10_000_000u32, fx, fy, fw, fh);
    let (fx, fy, fw, fh) = r.next("class sockets: maxPacketSize", "Наибольший пакет UDP, байт. 1400 — умолчание. Через Tailscale/VPN ставьте 1200 (MTU туннеля 1280), иначе пакеты дробятся и теряются.");
    ui.num_field(ui::id("net.packet"), &mut b.max_packet_size, 576u32, 1500u32, fx, fy, fw, fh);
    ui.text("Готовый файл: out\\launcher\\basic.cfg, серверу передаётся ключом -cfg. Значения пресетов расчётные — сверяйте по игре.", x, r.y + 20.0, 14, DIM);
}

fn malloc_cycle(ui: &Ui, cur: &mut String, list: &[String], fx: f32, fy: f32, fw: f32, fh: f32) {
    let mut opts: Vec<String> = vec![String::new(), "system".to_string()];
    opts.extend(list.iter().cloned());
    if !opts.iter().any(|o| o.eq_ignore_ascii_case(cur)) {
        opts.push(cur.clone());
    }
    let i = opts.iter().position(|o| o.eq_ignore_ascii_case(cur)).unwrap_or(0);
    let d = ui.cycle(if opts[i].is_empty() { "по умолчанию" } else { &opts[i] }, fx, fy, fw, fh, !opts[i].is_empty());
    if d != 0 {
        *cur = opts[(i as i32 + d).rem_euclid(opts.len() as i32) as usize].clone();
    }
}

fn ex_threads_cycle(ui: &Ui, v: &mut i32, fx: f32, fy: f32, fw: f32, fh: f32) {
    let label = if *v < 0 { "без ключа".to_string() } else { v.to_string() };
    let d = ui.cycle(&label, fx, fy, fw, fh, *v >= 0);
    if d != 0 {
        *v = (*v + 1 + d).rem_euclid(9) - 1;
    }
}

fn srv_keys(app: &mut App, ui: &Ui, x: f32, y: f32, w: f32) {
    let mallocs = app.mallocs.clone();
    let srv = &mut app.st.server;
    let (sk, hk) = (&mut srv.server_keys, &mut srv.hc_keys);
    let cw = 170.0;
    ui.text("Ключ", x + 12.0, y + 16.0, 14, DIM);
    ui.text("Сервер", x + 200.0, y + 16.0, 14, DIM);
    ui.text("Локальные HC", x + 200.0 + cw + 20.0, y + 16.0, 14, DIM);
    ui.text("Что делает и когда менять", x + 200.0 + 2.0 * cw + 38.0, y + 16.0, 14, DIM);
    let mut r = Rows { ui, x, y: y + 24.0, w, lw: 200.0, cw: 2.0 * cw + 20.0, h: 42.0, n: 0 };
    let hx = |fx: f32| fx + cw + 20.0;

    let (fx, fy, _, fh) = r.next("-limitFPS", "Потолок кадров. У сервера без ключа он равен 50. Поднимайте до 100–120, если серверу хватает ядра: ИИ и сеть считаются чаще. 0 — без ключа. Для HC — в слоте.");
    ui.num_field(ui::id("key.s.fps"), &mut sk.limit_fps, 0u32, 1000u32, fx, fy, 100.0, fh);
    ui.text("в слоте на вкладке «HC»", hx(fx), fy + 21.0, 14, DIM);
    let (fx, fy, _, fh) = r.next("-maxMem, МБ", "Предел памяти процесса. 0 — без ключа: движок сам берёт около 4/5 ОЗУ. Задавайте, только чтобы оставить память игре и другим HC.");
    ui.num_field(ui::id("key.s.mem"), &mut sk.max_mem, 0u32, 262_144u32, fx, fy, 100.0, fh);
    ui.num_field(ui::id("key.h.mem"), &mut hk.max_mem, 0u32, 262_144u32, hx(fx), fy, 100.0, fh);
    let (fx, fy, _, fh) = r.next("-malloc", "Распределитель памяти. «По умолчанию» — tbb4malloc_bi из игры. system — куча Windows (с ней -hugePages не действует). Менять ради опыта при вылетах по памяти.");
    malloc_cycle(ui, &mut sk.malloc, &mallocs, fx, fy, cw, fh);
    malloc_cycle(ui, &mut hk.malloc, &mallocs, hx(fx), fy, cw, fh);
    let (fx, fy, _, fh) = r.next("-cpuCount", "Сколько ядер видеть движку. 0 — без ключа, видит все. Нужен редко: ядра процессам и так раздаёт лаунчер («Ядра: разделить»).");
    ui.num_field(ui::id("key.s.cpu"), &mut sk.cpu_count, 0u32, 64u32, fx, fy, 100.0, fh);
    ui.num_field(ui::id("key.h.cpu"), &mut hk.cpu_count, 0u32, 64u32, hx(fx), fy, 100.0, fh);
    let (fx, fy, _, fh) = r.next("-exThreads", "Доп. потоки: 1 — файлы, 2 — текстуры, 4 — геометрия; сумма, 7 = все. Движок принимает 0–7. Без ключа решает сам по числу ядер.");
    ex_threads_cycle(ui, &mut sk.ex_threads, fx, fy, cw, fh);
    ex_threads_cycle(ui, &mut hk.ex_threads, hx(fx), fy, cw, fh);
    let (fx, fy, _, fh) = r.next("-enableHT", "Использовать и логические потоки (SMT), а не только физические ядра. Вкл для Ryzen 5 5600X.");
    ui.checkbox(&mut sk.enable_ht, fx, fy, fh, Some(("вкл", "выкл")));
    ui.checkbox(&mut hk.enable_ht, hx(fx), fy, fh, Some(("вкл", "выкл")));
    let (fx, fy, _, fh) = r.next("-hugePages", "Большие страницы памяти 2 МиБ: меньше промахов TLB. Работает, если Windows разрешает «Блокировку страниц в памяти» (на этом ПК — да).");
    ui.checkbox(&mut sk.huge_pages, fx, fy, fh, Some(("вкл", "выкл")));
    ui.checkbox(&mut hk.huge_pages, hx(fx), fy, fh, Some(("вкл", "выкл")));
    let (fx, fy, _, fh) = r.next("-loadMissionToMemory", "Сервер держит миссию в памяти и не читает PBO с диска заново для каждого входящего. Действует с выбранной миссией («Сервер: сценарий сразу»).");
    ui.checkbox(&mut sk.load_mission_to_memory, fx, fy, fh, Some(("вкл", "выкл")));
    ui.text("только сервер", hx(fx), fy + 21.0, 14, DIM);
    let (fx, fy, _, fh) = r.next("-autoInit", "Сервер сам запускает миссию, не дожидаясь первого игрока, — HC успевают зайти заранее. Требует persistent. Только режим «Сервер: сценарий сразу».");
    ui.checkbox(&mut sk.auto_init, fx, fy, fh, Some(("вкл", "выкл")));
    ui.text("только сервер", hx(fx), fy + 21.0, 14, DIM);
    let (fx, fy, _, fh) = r.next("-filePatching", "Читать распакованные файлы мимо PBO (разработка модов). Серверу и игре ключ ставится сам, если в пресете есть @Arma3MCP_Dev; галочка — принудительно.");
    ui.checkbox(&mut sk.file_patching, fx, fy, fh, Some(("всегда", "авто")));
    ui.checkbox(&mut hk.file_patching, hx(fx), fy, fh, Some(("вкл", "выкл")));
    ui.text("Игра запускается как раньше: -skipIntro -noSplash -world=empty -enableHT -hugePages. Итоговые строки — в out\\launcher\\plan_*.txt.", x, r.y + 18.0, 14, DIM);
}

fn srv_difficulty(app: &mut App, ui: &Ui, x: f32, y: f32, w: f32) {
    let d = &mut app.st.server.difficulty;
    let mut r = Rows { ui, x, y, w, lw: 250.0, cw: 170.0, h: 38.0, n: 0 };
    let (fx, fy, _, fh) = r.next("Писать сложность в профиль", "Блок DifficultyPresets (Custom) в out\\profiles\\server\\Users\\server\\server.Arma3Profile. Выкл — сервер берёт свои умолчания. Миссия всегда идёт со сложностью Custom.");
    ui.checkbox(&mut d.write_profile, fx, fy, fh, Some(("вкл", "выкл")));
    let (fx, fy, _, fh) = r.next("skillAI — умение ИИ, 0–1", "Общая хватка ИИ: скорость реакции, манёвры, наблюдательность. 0.5 — обычный уровень; 0.7–0.8 — заметно злее.");
    ui.num_field(ui::id("dif.skill"), &mut d.skill_ai, 0.0f64, 1.0f64, fx, fy, 100.0, fh);
    let (fx, fy, _, fh) = r.next("precisionAI — меткость ИИ, 0–1", "Меткость стрельбы ИИ. 0.5 — метко; 0.2–0.35 — чтобы ИИ не снимал с первого выстрела на 300 м.");
    ui.num_field(ui::id("dif.prec"), &mut d.precision_ai, 0.0f64, 1.0f64, fx, fy, 100.0, fh);
    let y1 = r.y + 6.0;
    let per_col = (server::FLAGS.len() + 1) / 2;
    let colw = w / 2.0;
    for (i, f) in server::FLAGS.iter().enumerate() {
        let (col, row) = (i / per_col, i % per_col);
        let cx = x + col as f32 * colw;
        let cy = y1 + row as f32 * 34.0;
        draw_rectangle(cx, cy, colw - 6.0, 32.0, if row % 2 == 0 { PANEL } else { BG });
        ui.text(&ui.fit(f.label, 186.0, 15), cx + 10.0, cy + 21.0, 15, TXT);
        let v = d.flag(f);
        let n = f.names.len() as i32;
        let dlt = ui.cycle(f.names[v as usize], cx + 196.0, cy + 3.0, 164.0, 26.0, v != f.default);
        if dlt != 0 {
            d.flags.insert(f.key.to_string(), (v as i32 + dlt).rem_euclid(n) as u32);
        }
        ui.wrap_n(f.hint, cx + 370.0, cy + 13.0, colw - 384.0, 12, DIM, 2);
    }
}

fn scenario_tab(app: &mut App, ui: &Ui, x: f32, y: f32, w: f32) {
    let sh = screen_height();
    let bottom = sh - 46.0;
    let running = app.session.is_some();
    let lw = 400.0;
    // Слева: миссии из MPMissions
    let rows = (((bottom - y - 32.0 - 150.0) / 28.0).floor() as usize).clamp(4, 40);
    let list_h = 32.0 + rows as f32 * 28.0;
    draw_rectangle(x, y, lw, list_h, PANEL);
    ui.text("Миссия (MPMissions)", x + 14.0, y + 22.0, 16, DIM);
    mission_list(app, ui, x, y, lw, rows, !running);
    ensure_minfo(app);
    let template = app.missions.get(app.mission_i).map(|m| m.template.clone()).unwrap_or_default();

    // Справа: шапка
    let rx = x + lw + 16.0;
    let rw = w - lw - 16.0;
    draw_rectangle(rx, y, rw, 84.0, PANEL);
    ui.text(&ui.fit(if template.is_empty() { "Миссия не выбрана" } else { &template }, rw - 150.0, 20), rx + 14.0, y + 26.0, 20, ACCENT);
    if ui.button_s("Перечитать", rx + rw - 126.0, y + 8.0, 114.0, 26.0, false, 14) {
        app.minfo = None;
        ensure_minfo(app);
        log(app, format!("Миссия {} перечитана.", template));
    }
    let dedicated = app.st.mode == Mode::Dedicated;
    {
        let Some((_, info)) = app.minfo.as_ref() else { return };
        let src = format!(
            "Параметров: {} · группы: {} · источник: {}",
            info.params.len(),
            if info.groups.is_empty() { format!("нет ({} в миссии не найден)", mission::SCENARIO_JSON) } else { format!("{} из {}", info.groups.len(), mission::SCENARIO_JSON) },
            info.source
        );
        ui.text(&ui.fit(&src, rw - 28.0, 13), rx + 14.0, y + 46.0, 13, DIM);
        if let Some(wn) = info.warnings.first() {
            let more = if info.warnings.len() > 1 { format!(" (и ещё {})", info.warnings.len() - 1) } else { String::new() };
            ui.text(&ui.fit(&format!("Замечание: {}{}", wn, more), rw - 28.0, 13), rx + 14.0, y + 63.0, 13, BAD);
        }
    }
    if dedicated {
        ui.text("Значения пишутся в server.cfg (class Missions → M1 → Params) при запуске.", rx + 14.0, y + 79.0, 13, OK);
    } else {
        ui.text("Сейчас режим «Хост: сценарий в игре» — параметры задаются в лобби.", rx + 14.0, y + 79.0, 13, BLUE);
        if !running && ui.button_s("Включить «Сервер: сценарий сразу»", rx + rw - 300.0, y + 56.0, 288.0, 24.0, false, 13) {
            app.st.mode = Mode::Dedicated;
        }
    }

    // Список параметров по группам
    enum Item {
        Head(String, String),
        P(usize),
    }
    let (_, info) = app.minfo.as_ref().unwrap();
    let mut items: Vec<Item> = Vec::new();
    for (g, note, idx) in mission::grouped(info) {
        if !g.is_empty() || !note.is_empty() {
            items.push(Item::Head(g, note));
        }
        items.extend(idx.into_iter().map(Item::P));
    }
    let area_y = y + 92.0;
    let area_b = bottom - 74.0;
    let max_top = items.len().saturating_sub(1);
    let d = ui.scroll_in(rx, area_y, rw, area_b - area_y);
    if d < 0 {
        app.scen_top = app.scen_top.saturating_sub(2);
    } else if d > 0 {
        app.scen_top += 2;
    }
    app.scen_top = app.scen_top.min(max_top);
    if items.is_empty() {
        ui.wrap(
            "У этой миссии нет class Params в description.ext (или миссия лежит не в MPMissions). Настраивать нечего: сервер запустит её как есть.",
            rx + 14.0, area_y + 30.0, rw - 28.0, 16, DIM,
        );
    }
    let saved = app.st.mission_params.entry(template.clone()).or_default();
    let mut yy = area_y;
    let mut drawn = 0usize;
    let mut stripe = 0usize;
    for it in items.iter().skip(app.scen_top) {
        match it {
            Item::Head(g, note) => {
                let h = if note.is_empty() { 30.0 } else { 46.0 };
                if yy + h > area_b {
                    break;
                }
                draw_rectangle(rx, yy + 2.0, rw, h - 4.0, PANEL2);
                draw_rectangle(rx, yy + 2.0, 4.0, h - 4.0, ACCENT);
                ui.text(&ui.fit(g, rw - 28.0, 17), rx + 14.0, yy + 21.0, 17, ACCENT);
                if !note.is_empty() {
                    ui.text(&ui.fit(note, rw - 28.0, 13), rx + 14.0, yy + 38.0, 13, DIM);
                }
                yy += h;
                stripe = 0;
            }
            Item::P(i) => {
                let p = &info.params[*i];
                let h = 38.0;
                if yy + h > area_b {
                    break;
                }
                draw_rectangle(rx, yy, rw, h - 2.0, if stripe % 2 == 0 { PANEL } else { BG });
                stripe += 1;
                ui.text(&ui.fit(&p.title, 300.0, 16), rx + 14.0, yy + 17.0, 16, TXT);
                ui.text(&ui.fit(&p.name, 300.0, 12), rx + 14.0, yy + 32.0, 12, DIM);
                let sel = mission::selected_index(p, Some(&*saved));
                let changed = sel != p.default_index;
                let label = match sel {
                    Some(k) => p.texts[k].clone(),
                    None => format!("{} (нет в списке значений)", p.default),
                };
                let n = p.values.len() as i32;
                let dlt = ui.cycle(&label, rx + 326.0, yy + 4.0, 300.0, 28.0, changed);
                if dlt != 0 && n > 0 {
                    let k = match sel {
                        Some(k) => (k as i32 + dlt).rem_euclid(n) as usize,
                        None => if dlt > 0 { 0 } else { (n - 1) as usize },
                    };
                    saved.retain(|key, _| !key.eq_ignore_ascii_case(&p.name));
                    if Some(k) != p.default_index {
                        saved.insert(p.name.clone(), p.values[k].clone());
                    }
                }
                let def = match p.default_index {
                    Some(k) => p.texts[k].clone(),
                    None => p.default.clone(),
                };
                let state = if changed { format!("изменено · в миссии: {}", def) } else { "как в миссии".to_string() };
                ui.text(&ui.fit(&state, rw - 650.0, 13), rx + 638.0, yy + 23.0, 13, if changed { ACCENT } else { DIM });
                yy += h;
            }
        }
        drawn += 1;
    }
    let left = items.len().saturating_sub(app.scen_top + drawn);
    if left > 0 || app.scen_top > 0 {
        ui.text(&format!("колесо мыши — прокрутка · выше {} · ниже {}", app.scen_top, left), rx + rw - 290.0, area_b + 14.0, 13, DIM);
    }
    if saved.is_empty() {
        app.st.mission_params.remove(&template);
    }

    // Кнопки
    let by = bottom - 38.0;
    ui.text("Скопировать настройки из другой миссии (совпадающие по имени параметры):", rx + 256.0, by - 8.0, 13, DIM);
    let has_saved = app.st.mission_params.get(&template).map(|m| !m.is_empty()).unwrap_or(false);
    if ui.button_s("Сбросить к умолчаниям миссии", rx, by, 244.0, 36.0, false, 15) && has_saved {
        app.st.mission_params.remove(&template);
        log(app, format!("Параметры миссии {} сброшены к умолчаниям.", template));
    }
    let sources: Vec<String> = app.st.mission_params.iter().filter(|(k, m)| **k != template && !m.is_empty()).map(|(k, _)| k.clone()).collect();
    if sources.is_empty() {
        draw_rectangle(rx + 256.0, by, rw - 256.0, 36.0, BG);
        ui.text("у других миссий пока нет изменённых параметров", rx + 268.0, by + 23.0, 14, DIM);
    } else {
        app.copy_i = app.copy_i.min(sources.len() - 1);
        let dlt = ui.cycle(&sources[app.copy_i], rx + 256.0, by, rw - 256.0 - 150.0, 36.0, false);
        if dlt != 0 {
            app.copy_i = (app.copy_i as i32 + dlt).rem_euclid(sources.len() as i32) as usize;
        }
        if ui.button_s("Скопировать", rx + rw - 142.0, by, 142.0, 36.0, false, 15) {
            let src_name = sources[app.copy_i].clone();
            let src = app.st.mission_params.get(&src_name).cloned().unwrap_or_default();
            let (copied, total) = match app.minfo.as_ref() {
                Some((_, info)) => (mission::copy_matching(info, &src), src.len()),
                None => (Default::default(), src.len()),
            };
            let n = copied.len();
            let entry = app.st.mission_params.entry(template.clone()).or_default();
            for (k, v) in copied {
                entry.retain(|key, _| !key.eq_ignore_ascii_case(&k));
                entry.insert(k, v);
            }
            if entry.is_empty() {
                app.st.mission_params.remove(&template);
            }
            log(app, format!("Из {} скопировано параметров: {} из {} (совпали имя и значение).", src_name, n, total));
        }
    }

    // Слева внизу: что попадёт в server.cfg
    let py = y + list_h + 8.0;
    draw_rectangle(x, py, lw, (bottom - py).max(40.0), PANEL);
    ui.text("В server.cfg попадёт", x + 14.0, py + 22.0, 15, DIM);
    if let Some((_, info)) = app.minfo.as_ref() {
        let vals = mission::resolved(info, app.st.mission_params.get(&template));
        let text = if vals.is_empty() { "class Params не пишется: параметров нет.".to_string() } else { vals.iter().map(|(k, v)| format!("{} = {};", k, v)).collect::<Vec<_>>().join("  ") };
        let lines = (((bottom - py - 40.0) / 17.0).floor() as usize).max(1);
        ui.wrap_n(&text, x + 14.0, py + 42.0, lw - 28.0, 13, if dedicated { TXT } else { DIM }, lines);
    }
}

fn save(app: &mut App) {
    match plan::write_files(&app.plan, &app.out) {
        Ok(v) => {
            app.status = format!("Сохранено {} файла(ов) в {}", v.len(), app.out.display());
            app.saved = true;
        }
        Err(e) => {
            app.status = format!("Не удалось сохранить: {}", e);
            app.saved = false;
        }
    }
}

/// Пресет с меткой версии («… v20 …») выбирает миссию этой же версии (шаблон вида *_v20.Карта).
fn sync_mission(app: &mut App) {
    app.synced_preset = app.preset_i;
    let Some(p) = app.presets.get(app.preset_i) else { return };
    let ver = p.name.split(|c: char| !(c.is_ascii_alphanumeric())).find(|w| w.len() > 1 && w.starts_with('v') && w[1..].chars().all(|c| c.is_ascii_digit()));
    let Some(ver) = ver else { return };
    let tag = format!("_{}.", ver);
    if let Some(i) = app.missions.iter().position(|m| m.template.contains(&tag)) {
        app.mission_i = i;
        app.mission_top = i.saturating_sub(3);
    }
}

/// Аллокаторы из папки игры Dll (tbb4malloc_bi, jemalloc_bi …) — варианты для -malloc.
fn list_mallocs(game: Option<&PathBuf>) -> Vec<String> {
    let mut v: Vec<String> = game
        .and_then(|g| std::fs::read_dir(g.join("Dll")).ok())
        .map(|rd| {
            rd.flatten()
                .filter_map(|e| {
                    let n = e.file_name().to_string_lossy().to_lowercase();
                    n.strip_suffix("_x64.dll").filter(|s| s.contains("malloc")).map(|s| s.to_string())
                })
                .collect()
        })
        .unwrap_or_default();
    v.sort();
    v
}

/// IPv4 этого ПК со стороны адреса `towards`: сокет UDP только «примеривается» к маршруту, пакеты не отправляются.
fn local_ip_towards(towards: &str) -> String {
    let Ok(sock) = std::net::UdpSocket::bind("0.0.0.0:0") else { return String::new() };
    if sock.connect((towards, 9)).is_err() {
        return String::new();
    }
    match sock.local_addr() {
        Ok(a) if !a.ip().is_loopback() && !a.ip().is_unspecified() => a.ip().to_string(),
        _ => String::new(),
    }
}

/// --dump-params <файл.pbo | папка миссии>: печатает разобранные параметры миссии и выходит (без окна).
fn dump_params(path: &str) {
    let p = std::path::Path::new(path);
    let info = if p.is_dir() {
        mission::load(&mission::DirSource(p.to_path_buf()), path)
    } else {
        match pbo_read::Pbo::open(p) {
            Ok(pbo) => mission::load(&pbo, path),
            Err(e) => {
                println!("ОШИБКА: {}", e);
                return;
            }
        }
    };
    println!("источник: {}\ndescription.ext: {}\nпараметров: {}", info.source, if info.found { "есть" } else { "нет" }, info.params.len());
    for (g, note, idx) in mission::grouped(&info) {
        if !g.is_empty() {
            println!("[{}] {}", g, note);
        }
        for i in idx {
            let p = &info.params[i];
            println!("  {} «{}» values={:?} texts={:?} default={} ({:?})", p.name, p.title, p.values, p.texts, p.default, p.default_index);
        }
    }
    for w in &info.warnings {
        println!("замечание: {}", w);
    }
}

fn main() {
    if let Some(p) = arg_after("--dump-params") {
        dump_params(&p);
        return;
    }
    macroquad::Window::from_config(window_conf(), amain());
}

async fn amain() {
    let shot = arg_after("--screenshot");
    let test = arg_after("--self-test");
    let quiet = shot.is_some() || test.is_some();

    let ui = Ui::new(ui::load_font(), quiet);
    let root = settings::app_root();
    let out = plan::out_dir();
    let settings_path = root.join(settings::FILE);
    let (st, note) = settings::load(&settings_path);

    let mut scan = scan::scan();
    if !st.game_dir.trim().is_empty() {
        let g = PathBuf::from(st.game_dir.trim());
        if g.join("arma3_x64.exe").exists() {
            scan.game_dir = Some(g);
        }
    }
    let plan = plan::build(&scan);
    let n_tabs = TABS.len();
    let start_tab = arg_after("--tab").and_then(|s| s.parse::<usize>().ok()).map(|n| n.clamp(1, n_tabs) - 1).unwrap_or(0);
    let presets = launcher::list_presets();
    let missions = scan.game_dir.as_ref().map(|g| launcher::list_missions(g)).unwrap_or_default();
    let mallocs = list_mallocs(scan.game_dir.as_ref());
    let host_ip = local_ip_towards(hc::remote(&st.slots).first().map(|s| s.ip.as_str()).unwrap_or("192.168.1.1"));
    let mut app = App {
        scan,
        plan,
        tab: start_tab,
        status: "Готово: прочитаны настройки и журнал игры (только чтение).".into(),
        saved: false,
        presets,
        missions,
        preset_i: 0,
        mission_i: 0,
        mission_top: 0,
        synced_preset: usize::MAX,
        st_disk: st.clone(),
        st,
        settings_path,
        out,
        persist: !quiet,
        last_save: 0.0,
        save_failed: false,
        session: None,
        launch_msg: String::new(),
        journal: Vec::new(),
        srv_page: arg_after("--sub").and_then(|s| s.parse::<usize>().ok()).map(|n| n.clamp(1, SRV_PAGES.len()) - 1).unwrap_or(0),
        minfo: None,
        scen_top: 0,
        copy_i: 0,
        mallocs,
        host_ip,
    };
    // Настройки: строка в журнал, если файл не прочитан; файл по умолчанию создаётся сразу.
    let missing = !app.settings_path.exists();
    if let Some(n) = note {
        log(&mut app, n);
    }
    if missing || app.persist {
        // Новый или повреждённый файл заменяется рабочим (копия повреждённого уже лежит в settings.json.bad).
        if missing || settings::load(&app.settings_path).1.is_some() {
            if let Err(e) = settings::save(&app.settings_path, &app.st) {
                log(&mut app, format!("Не удалось записать {}: {}", app.settings_path.display(), e));
            }
        }
    }
    // Последние выбранные пресет и миссия — из settings.json; при первом запуске миссия подбирается по версии пресета.
    if let Some(i) = app.presets.iter().position(|p| p.name == app.st.preset) {
        app.preset_i = i;
    }
    if let Some(m) = arg_after("--mission") {
        app.st.mission = m;
    }
    match app.missions.iter().position(|m| m.template == app.st.mission) {
        Some(i) => {
            app.mission_i = i;
            app.mission_top = i.saturating_sub(3);
            app.synced_preset = app.preset_i;
        }
        None => sync_mission(&mut app),
    }
    if arg_after("--mode").as_deref() == Some("dedicated") {
        app.st.mode = Mode::Dedicated;
    }

    let mut frame = 0u32;
    let mut steps: Vec<(String, bool, String)> = Vec::new();
    let mut panels_seen = 0usize;
    let mut tabs_seen = vec![false; n_tabs];
    let mut pages_seen = vec![false; SRV_PAGES.len()];
    let tab_keys = [KeyCode::Key1, KeyCode::Key2, KeyCode::Key3, KeyCode::Key4, KeyCode::Key5, KeyCode::Key6, KeyCode::Key7, KeyCode::Key8, KeyCode::Key9];
    loop {
        if quiet && frame == 1 {
            win::lower(TITLE);
        }
        if !quiet && !ui.typing() {
            for (i, k) in tab_keys.iter().enumerate() {
                if is_key_pressed(*k) {
                    app.tab = i;
                }
            }
            if is_key_pressed(KeyCode::S) {
                save(&mut app);
            }
        }
        if test.is_some() {
            // Сценарий самопроверки: пройти по всем вкладкам и страницам «Сервера», как человек клавишами 1–9.
            app.tab = ((frame / 12) as usize).min(n_tabs - 1);
            if app.tab == 2 {
                app.srv_page = ((frame % 12) / 3) as usize;
            }
        }
        if let Some(s) = app.session.as_mut() {
            s.update(get_time());
        }
        ui.begin_frame();
        let panels = draw(&mut app, &ui);
        ui.end_frame();
        panels_seen = panels_seen.max(panels);
        tabs_seen[app.tab] = true;
        if app.tab == 2 {
            pages_seen[app.srv_page] = true;
        }
        frame += 1;

        // Выбор пользователя → настройки → диск.
        if let Some(p) = app.presets.get(app.preset_i) {
            if app.st.preset != p.name {
                app.st.preset = p.name.clone();
            }
        }
        if let Some(m) = app.missions.get(app.mission_i) {
            if app.st.mission != m.template {
                app.st.mission = m.template.clone();
            }
        }
        if !ui.typing() {
            hc::normalize(&mut app.st.slots);
            app.st.server.normalize();
            persist(&mut app, false);
        }

        if let Some(path) = &shot {
            if frame == 120 {
                save_screenshot(path);
                break;
            }
        }
        if let Some(path) = &test {
            if frame == 110 {
                self_test(&mut app, &mut steps, panels_seen, &tabs_seen, &pages_seen);
                let list: Vec<String> = steps
                    .iter()
                    .map(|(s, p, d)| format!("{{\"step\": \"{}\", \"passed\": {}, \"detail\": \"{}\"}}", s, p, d.replace('\\', "/").replace('"', "'").replace('\n', " ")))
                    .collect();
                let json = format!("{{\"version\": 2, \"steps\": [{}]}}\n", list.join(", "));
                if let Some(dir) = std::path::Path::new(path).parent() {
                    let _ = std::fs::create_dir_all(dir);
                }
                let _ = std::fs::write(path, json);
                break;
            }
        }
        next_frame().await;
    }
    persist(&mut app, true);
}

/// Самопроверка: чтение ПК и игры, пробная подготовка запуска (ничего не запускается), настройки,
/// сценарий, отрисовка всех вкладок.
fn self_test(app: &mut App, steps: &mut Vec<(String, bool, String)>, panels_seen: usize, tabs_seen: &[bool], pages_seen: &[bool]) {
    let r = app.scan.rpt.as_ref();
    steps.push((
        "move".into(),
        app.scan.logical_cpus > 0 && (r.is_some() || !app.scan.cfg.is_empty()),
        format!(
            "прочитано: {} потоков, {:.0} ГБ ОЗУ, настроек Arma3.cfg {}, журнал {} ({} минутных замеров FPS)",
            app.scan.logical_cpus,
            app.scan.ram_gb,
            app.scan.cfg.len(),
            r.map(|r| r.path.file_name().unwrap().to_string_lossy().to_string()).unwrap_or("нет".into()),
            r.map(|r| r.perf.len()).unwrap_or(0)
        ),
    ));
    save(app);
    let files_ok = app.plan.files.iter().all(|(n, _)| app.out.join(n).exists());
    // Пробный прогон обоих режимов: команды готовятся и проверяются, ничего не запускается.
    let keep = app.st.clone();
    let mut lines = Vec::new();
    let mut launch_ok = !app.presets.is_empty();
    let want_hc = hc::local(&app.st.slots).len();
    for mode in [Mode::HostInGame, Mode::Dedicated] {
        app.st.mode = mode;
        match prepare_launch(app, true) {
            Ok(specs) => {
                let hcs: Vec<&launcher::Spec> = specs.iter().filter(|s| s.is_hc).collect();
                let hc_ok = hcs.iter().all(|s| s.args.iter().any(|a| a == "-client") && s.args.iter().any(|a| a.starts_with("-connect=")) && s.wait_for_host.is_some());
                launch_ok &= hcs.len() == want_hc && hc_ok;
                lines.push(format!("{:?}: процессов {}, локальных HC {}", mode, specs.len(), hcs.len()));
            }
            Err(e) => {
                launch_ok = false;
                lines.push(format!("{:?}: {}", mode, e));
            }
        }
    }
    let cfg = std::fs::read_to_string(app.out.join("launcher").join("server.cfg")).unwrap_or_default();
    let cfg_ok = cfg.contains("headlessClients[]") && cfg.contains("class Missions") && cfg.contains("class M1");
    let basic_ok = !app.st.server.basic.enabled || app.out.join("launcher").join("basic.cfg").exists();
    let prof = std::fs::read_to_string(app.out.join("profiles").join("server").join("Users").join("server").join("server.Arma3Profile")).unwrap_or_default();
    let prof_ok = !app.st.server.difficulty.write_profile || prof.matches("class DifficultyPresets").count() == 1;
    app.st = keep;
    let pbo_ok = pbo::verify_pbo(&app.out.join("@A3Opt_HC").join("addons").join("a3opt_hc.pbo")).map(|n| n.contains(&"config.cpp".to_string()) && n.contains(&"fn_init.sqf".to_string())).unwrap_or(false);
    let mods = app.presets.get(app.preset_i).map(|p| p.mods.len()).unwrap_or(0);
    steps.push((
        "act".into(),
        app.saved && files_ok && launch_ok && pbo_ok && cfg_ok && basic_ok && prof_ok && mods > 0,
        format!(
            "пресет «{}»: модов {}; {}; server.cfg: {}; basic.cfg: {}; профиль сервера: {}; аддон-балансир собран и перечитан: {}; (игра не запускалась — пробный прогон)",
            app.presets.get(app.preset_i).map(|p| p.name.clone()).unwrap_or_default(),
            mods,
            lines.join("; "),
            if cfg_ok { "да" } else { "нет" },
            if basic_ok { "да" } else { "нет" },
            if prof_ok { "да" } else { "нет" },
            if pbo_ok { "да" } else { "нет" }
        ),
    ));
    // Настройки: круг через JSON и наличие файла на диске.
    let round = Settings::from_json(&app.st.to_json()).map(|s| s == app.st).unwrap_or(false);
    steps.push((
        "settings".into(),
        round && app.settings_path.exists(),
        format!("{}: файл {}, круг JSON {}", app.settings_path.display(), if app.settings_path.exists() { "есть" } else { "нет" }, if round { "сошёлся" } else { "НЕ сошёлся" }),
    ));
    // Сценарий: выбранная миссия разобрана без паники; параметры перечислены.
    ensure_minfo(app);
    let (tpl, info) = app.minfo.clone().unwrap_or_default();
    steps.push((
        "scenario".into(),
        !app.missions.is_empty(),
        format!("миссия {}: description.ext {}, параметров {}, групп {}, замечаний {}", tpl, if info.found { "прочитан" } else { "нет" }, info.params.len(), info.groups.len(), info.warnings.len()),
    ));
    steps.push((
        "hud".into(),
        panels_seen >= 4 && tabs_seen.iter().all(|t| *t) && pages_seen.iter().all(|t| *t),
        format!(
            "нарисованы шапка, вкладки, содержимое и строка состояния; открыто вкладок {}/{}, страниц «Сервера» {}/{}",
            tabs_seen.iter().filter(|t| **t).count(),
            tabs_seen.len(),
            pages_seen.iter().filter(|t| **t).count(),
            pages_seen.len()
        ),
    ));
}

