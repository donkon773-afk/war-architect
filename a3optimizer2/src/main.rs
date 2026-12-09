// Arma 3 performance optimizer: reads the game's own settings and log (read-only),
// explains where the time goes and writes ready launch files into app/out/.
mod launcher;
mod pbo;
mod plan;
mod scan;

use macroquad::prelude::*;
use plan::{Plan, Verdict};
use scan::Scan;

const TITLE: &str = "Arma 3 - Optimizer";
const BG: Color = Color::new(0.09, 0.10, 0.11, 1.0);
const PANEL: Color = Color::new(0.14, 0.15, 0.16, 1.0);
const PANEL2: Color = Color::new(0.18, 0.19, 0.20, 1.0);
const ACCENT: Color = Color::new(0.80, 0.62, 0.22, 1.0); // military sand
const TXT: Color = Color::new(0.90, 0.90, 0.88, 1.0);
const DIM: Color = Color::new(0.62, 0.63, 0.62, 1.0);
const OK: Color = Color::new(0.45, 0.75, 0.40, 1.0);
const BAD: Color = Color::new(0.85, 0.38, 0.32, 1.0);
const BLUE: Color = Color::new(0.38, 0.60, 0.85, 1.0);

const TABS: [&str; 6] = ["Лаунчер", "Обзор", "Запуск", "Графика", "Ядра", "Журнал FPS"];

struct Ui {
    font: Option<Font>,
}

impl Ui {
    fn text(&self, s: &str, x: f32, y: f32, size: u16, c: Color) {
        draw_text_ex(s, x, y, TextParams { font: self.font.as_ref(), font_size: size, color: c, ..Default::default() });
    }
    fn width(&self, s: &str, size: u16) -> f32 {
        measure_text(s, self.font.as_ref(), size, 1.0).width
    }
    /// Draws wrapped text and returns the y after the last line.
    fn wrap(&self, s: &str, x: f32, mut y: f32, w: f32, size: u16, c: Color) -> f32 {
        let lh = size as f32 * 1.3;
        let mut line = String::new();
        for word in s.split_whitespace() {
            let test = if line.is_empty() { word.to_string() } else { format!("{} {}", line, word) };
            if self.width(&test, size) > w && !line.is_empty() {
                self.text(&line, x, y, size, c);
                y += lh;
                line = word.to_string();
            } else {
                line = test;
            }
        }
        if !line.is_empty() {
            self.text(&line, x, y, size, c);
            y += lh;
        }
        y
    }
}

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
    mode: launcher::Mode,
    hc_count: u32,
    split: bool,
    balancer: bool,
    session: Option<launcher::Session>,
    launch_msg: String,
}

fn window_conf() -> Conf {
    Conf { window_title: TITLE.into(), window_width: 1280, window_height: 800, high_dpi: false, window_resizable: true, ..Default::default() }
}

#[cfg(windows)]
mod win {
    #[link(name = "user32")]
    extern "system" {
        fn FindWindowW(class: *const u16, title: *const u16) -> isize;
        fn SetWindowPos(h: isize, after: isize, x: i32, y: i32, cx: i32, cy: i32, flags: u32) -> i32;
    }
    /// Sends the window behind the others without activating it (screenshot / self-test runs).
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
}
#[cfg(not(windows))]
mod win {
    pub fn lower(_t: &str) {}
}

fn arg_after(flag: &str) -> Option<String> {
    let a: Vec<String> = std::env::args().collect();
    a.iter().position(|x| x == flag).and_then(|i| a.get(i + 1).cloned())
}

fn save_screenshot(path: &str) {
    // macroquad's export_png already writes the screen upright.
    let out = get_screen_data();
    if let Some(dir) = std::path::Path::new(path).parent() {
        let _ = std::fs::create_dir_all(dir);
    }
    out.export_png(path);
}

fn button(ui: &Ui, label: &str, x: f32, y: f32, w: f32, h: f32, active: bool) -> bool {
    let (mx, my) = mouse_position();
    let hover = mx >= x && mx <= x + w && my >= y && my <= y + h;
    let col = if active { ACCENT } else if hover { PANEL2 } else { PANEL };
    draw_rectangle(x, y, w, h, col);
    draw_rectangle_lines(x, y, w, h, 1.0, if active { ACCENT } else { Color::new(0.3, 0.3, 0.3, 1.0) });
    let tw = ui.width(label, 18);
    ui.text(label, x + (w - tw) / 2.0, y + h / 2.0 + 6.0, 18, if active { BG } else { TXT });
    hover && is_mouse_button_pressed(MouseButton::Left)
}

fn card(ui: &Ui, x: f32, y: f32, w: f32, title: &str, value: &str, good: Option<bool>) {
    draw_rectangle(x, y, w, 74.0, PANEL);
    let c = match good { Some(true) => OK, Some(false) => BAD, None => ACCENT };
    draw_rectangle(x, y, 4.0, 74.0, c);
    ui.text(title, x + 14.0, y + 24.0, 16, DIM);
    ui.text(value, x + 14.0, y + 56.0, 24, TXT);
}

/// Draws everything; returns how many panels were drawn (used by the self-test).
fn draw(app: &mut App, ui: &Ui) -> usize {
    clear_background(BG);
    let sw = screen_width();
    let mut panels = 0;

    // Header
    draw_rectangle(0.0, 0.0, sw, 80.0, PANEL);
    draw_rectangle(0.0, 78.0, sw, 2.0, ACCENT);
    ui.text("ARMA 3 · ОПТИМИЗАТОР ПРОИЗВОДИТЕЛЬНОСТИ", 24.0, 36.0, 26, ACCENT);
    let hw = format!(
        "{}  ·  {} потоков  ·  {:.0} ГБ ОЗУ  ·  {}",
        app.scan.rpt.as_ref().map(|r| r.cpu_name.trim().to_string()).filter(|s| !s.is_empty()).unwrap_or_else(|| "ЦП".into()),
        app.plan.layout.threads,
        app.scan.ram_gb,
        app.scan.rpt.as_ref().map(|r| r.gpu_name.clone()).filter(|s| !s.is_empty()).unwrap_or_else(|| "видеокарта: нет данных".into())
    );
    ui.text(&hw, 24.0, 64.0, 16, DIM);
    panels += 1;

    // Tabs
    for (i, t) in TABS.iter().enumerate() {
        if button(ui, &format!("{} {}", i + 1, t), 24.0 + i as f32 * 158.0, 94.0, 150.0, 38.0, app.tab == i) {
            app.tab = i;
        }
    }
    if button(ui, "S  Сохранить файлы", sw - 244.0, 94.0, 220.0, 38.0, false) {
        save(app);
    }
    panels += 1;

    let x = 24.0;
    let y = 152.0;
    let w = sw - 48.0;
    match app.tab {
        0 => launcher_tab(app, ui, x, y, w),
        1 => overview(app, ui, x, y, w),
        2 => launch(app, ui, x, y, w),
        3 => graphics(app, ui, x, y, w),
        4 => cores(app, ui, x, y, w),
        _ => perf_log(app, ui, x, y, w),
    }
    panels += 1;

    // Status bar
    let sh = screen_height();
    draw_rectangle(0.0, sh - 34.0, sw, 34.0, PANEL);
    ui.text(&app.status, 24.0, sh - 11.0, 16, if app.saved { OK } else { DIM });
    let hint = "1–6 вкладки · S сохранить в папку out · файлы игры не изменяются";
    ui.text(hint, sw - ui.width(hint, 16) - 24.0, sh - 11.0, 16, DIM);
    panels += 1;
    panels
}

fn overview(app: &App, ui: &Ui, x: f32, y: f32, w: f32) {
    let cw = (w - 3.0 * 16.0) / 4.0;
    let r = app.scan.rpt.as_ref();
    card(ui, x, y, cw, "Логических потоков ЦП", &app.plan.layout.threads.to_string(), Some(true));
    card(ui, x + (cw + 16.0), y, cw, "Распределитель памяти", &r.map(|r| r.allocator.clone()).filter(|s| !s.is_empty()).unwrap_or("нет данных".into()), r.map(|r| r.allocator.contains("tbb") || r.allocator.contains("jemalloc")));
    card(ui, x + 2.0 * (cw + 16.0), y, cw, "Большие страницы 2 МиБ", if r.map(|r| r.large_pages).unwrap_or(false) { "доступны" } else { "нет" }, Some(r.map(|r| r.large_pages).unwrap_or(false)));
    card(ui, x + 3.0 * (cw + 16.0), y, cw, "Версия игры / модов", &r.map(|r| format!("{} / {}", r.version, r.mod_count)).unwrap_or("—".into()), None);

    let mut yy = y + 110.0;
    draw_rectangle(x, yy - 8.0, w, 360.0, PANEL);
    yy += 22.0;
    ui.text("Почему ядра загружены неравномерно", x + 18.0, yy, 22, ACCENT);
    yy += 34.0;
    let items = [
        "В движке Arma 3 весь ИИ, скрипты SQF, сеть и большая часть физики считаются в одном «главном потоке». Остальные потоки (загрузка файлов, звук, текстуры, часть симуляции техники — задачи EntityMTSimJob) помогают, но ждут главный поток. Поэтому одно ядро загружено на 100 %, а остальные — наполовину.",
        "Переписать это в самом движке нельзя: исходный код закрыт, а изменённый arma3_x64.exe не пройдёт проверку подписи и BattlEye — это бан в сетевой игре. Поэтому программа не трогает файлы игры.",
        "Что реально работает: (1) правильные ключи запуска — движок проверяет их в коде, см. вкладку «Запуск»; (2) вынести ИИ в отдельный процесс — headless-клиент. У него свой главный поток на своём ядре, и это единственный способ задействовать больше ядер под ИИ (вкладка «Ядра»); (3) меньше ошибок скриптов и юнитов в зоне симуляции (вкладка «Журнал FPS»).",
        "Видеокарта у вас почти не узкое место: падение FPS идёт вместе с ростом числа юнитов, а не с графикой. Настройки на вкладке «Графика» дают запас по видеокарте и убирают рывки от синхронизации.",
    ];
    for it in items {
        draw_circle(x + 26.0, yy - 6.0, 4.0, ACCENT);
        yy = ui.wrap(it, x + 40.0, yy, w - 70.0, 17, TXT) + 10.0;
    }
}

fn launch(app: &App, ui: &Ui, x: f32, y: f32, w: f32) {
    draw_rectangle(x, y, w, 40.0, PANEL2);
    ui.text("Ключ", x + 14.0, y + 26.0, 17, DIM);
    ui.text("Сейчас", x + 200.0, y + 26.0, 17, DIM);
    ui.text("Совет", x + 310.0, y + 26.0, 17, DIM);
    ui.text("Почему", x + 440.0, y + 26.0, 17, DIM);
    let mut yy = y + 44.0;
    for (i, p) in app.plan.params.iter().enumerate() {
        let h = 44.0;
        draw_rectangle(x, yy, w, h, if i % 2 == 0 { PANEL } else { BG });
        ui.text(&p.flag, x + 14.0, yy + 28.0, 18, TXT);
        ui.text(if p.present { "есть" } else { "нет" }, x + 200.0, yy + 28.0, 17, if p.present { OK } else { DIM });
        let col = match p.verdict { Verdict::Keep | Verdict::Add => OK, Verdict::Remove => BAD, Verdict::Skip => DIM, Verdict::Optional => BLUE };
        ui.text(p.verdict.label(), x + 310.0, yy + 28.0, 17, col);
        ui.wrap(&p.why, x + 440.0, yy + 18.0, w - 460.0, 14, DIM);
        yy += h;
    }
    yy += 18.0;
    ui.text("Итоговая строка запуска (в файле play_optimized.bat):", x, yy, 18, ACCENT);
    ui.wrap(&app.plan.launch_line, x, yy + 28.0, w, 17, TXT);
}

fn graphics(app: &App, ui: &Ui, x: f32, y: f32, w: f32) {
    let src = app.scan.cfg_path.as_ref().map(|p| p.display().to_string()).unwrap_or("Arma3.cfg не найден".into());
    ui.text(&format!("Прочитано: {}", src), x, y + 4.0, 16, DIM);
    let yy0 = y + 22.0;
    draw_rectangle(x, yy0, w, 40.0, PANEL2);
    ui.text("Настройка", x + 14.0, yy0 + 26.0, 17, DIM);
    ui.text("Сейчас", x + 250.0, yy0 + 26.0, 17, DIM);
    ui.text("Совет", x + 350.0, yy0 + 26.0, 17, DIM);
    ui.text("Почему", x + 450.0, yy0 + 26.0, 17, DIM);
    let mut yy = yy0 + 44.0;
    if app.plan.cfg.is_empty() {
        ui.text("Все проверяемые значения уже оптимальны.", x + 14.0, yy + 28.0, 18, OK);
    }
    for (i, c) in app.plan.cfg.iter().enumerate() {
        draw_rectangle(x, yy, w, 50.0, if i % 2 == 0 { PANEL } else { BG });
        ui.text(c.key, x + 14.0, yy + 30.0, 18, TXT);
        ui.text(&c.now, x + 250.0, yy + 30.0, 18, BAD);
        ui.text(&c.new, x + 350.0, yy + 30.0, 18, OK);
        ui.wrap(c.why, x + 450.0, yy + 20.0, w - 470.0, 15, DIM);
        yy += 50.0;
    }
    yy += 20.0;
    ui.wrap("Эти значения записываются в файл-подсказку в папке out. Сам Arma3.cfg программа не меняет: закройте игру, сделайте копию файла и перенесите строки вручную.", x, yy, w, 16, DIM);
}

fn cores(app: &App, ui: &Ui, x: f32, y: f32, w: f32) {
    let l = &app.plan.layout;
    ui.text("Распределение потоков процессора (ядро = 2 потока)", x, y + 6.0, 20, ACCENT);
    let n = l.threads as usize;
    let bw = ((w - (n as f32 - 1.0) * 6.0) / n as f32).min(90.0);
    let by = y + 30.0;
    for t in 0..n {
        let bit = 1u64 << t;
        let (c, lab) = if l.client_mask & bit != 0 { (ACCENT, "игра") } else if l.hc_mask & bit != 0 && l.hc_mask != l.server_mask { (BLUE, "HC · ИИ") } else if l.server_mask & bit != 0 { (OK, "сервер") } else { (PANEL2, "—") };
        let bx = x + t as f32 * (bw + 6.0);
        draw_rectangle(bx, by, bw, 80.0, c);
        ui.text(&format!("{}", t), bx + 8.0, by + 24.0, 18, BG);
        ui.text(lab, bx + 8.0, by + 66.0, 15, BG);
        if t % 2 == 1 {
            ui.text(&format!("ядро {}", t / 2), bx - bw / 2.0 - 4.0, by + 104.0, 15, DIM);
        }
    }
    let mut yy = by + 140.0;
    let lines = [
        format!("Игра: маска {} (потоки {}).", plan::mask_hex(l.client_mask), bits(l.client_mask)),
        format!("Локальный сервер: маска {} (потоки {}).", plan::mask_hex(l.server_mask), bits(l.server_mask)),
        format!("Headless-клиент (весь ИИ миссии): маска {} (потоки {}).", plan::mask_hex(l.hc_mask), bits(l.hc_mask)),
    ];
    for s in &lines {
        ui.text(s, x, yy, 18, TXT);
        yy += 28.0;
    }
    yy += 8.0;
    let have = format!(
        "У вас уже есть профиль headless-клиента: {}; server.cfg с разрешением HC: {}.",
        if app.scan.headless_profile { "да" } else { "нет" },
        if app.scan.server_cfg { "да" } else { "нет" }
    );
    ui.text(&have, x, yy, 17, if app.scan.headless_profile && app.scan.server_cfg { OK } else { DIM });
    yy += 34.0;
    ui.wrap("Файл play_split_cores.bat запускает сервер, затем headless-клиент и игру, каждый на своих ядрах. Миссия (Antistasi) сама передаёт ИИ на HC, и главный поток вашей игры освобождается: на одном ПК это обычно даёт больше FPS при 150+ юнитах. Это эксперимент: сравните FPS в вашем мониторе NAPF с обычным запуском. Если миссия не поддерживает HC, используйте play_optimized.bat.", x, yy, w, 16, DIM);
}

fn bits(m: u64) -> String {
    let v: Vec<String> = (0..64).filter(|b| m & (1u64 << b) != 0).map(|b| b.to_string()).collect();
    v.join(",")
}

fn perf_log(app: &App, ui: &Ui, x: f32, y: f32, w: f32) {
    let Some(r) = app.scan.rpt.as_ref() else {
        ui.text("Журнал игры не найден.", x, y + 20.0, 20, DIM);
        return;
    };
    ui.text(&format!("Журнал: {}", r.path.display()), x, y + 4.0, 15, DIM);
    let gx = x;
    let gy = y + 20.0;
    let gw = w * 0.64;
    let gh = 330.0;
    draw_rectangle(gx, gy, gw, gh, PANEL);
    if r.perf.len() >= 2 {
        let maxf = r.perf.iter().map(|s| s.fps).fold(60.0f32, f32::max);
        let maxu = r.perf.iter().map(|s| s.units).fold(50.0f32, f32::max);
        let n = r.perf.len() as f32 - 1.0;
        let px = |i: usize| gx + 40.0 + (gw - 60.0) * i as f32 / n;
        let pyf = |v: f32| gy + gh - 30.0 - (gh - 50.0) * v / maxf;
        let pyu = |v: f32| gy + gh - 30.0 - (gh - 50.0) * v / maxu;
        for k in 0..=4 {
            let v = maxf * k as f32 / 4.0;
            draw_line(gx + 40.0, pyf(v), gx + gw - 20.0, pyf(v), 1.0, Color::new(0.25, 0.25, 0.25, 1.0));
            ui.text(&format!("{:.0}", v), gx + 6.0, pyf(v) + 5.0, 14, DIM);
        }
        for i in 1..r.perf.len() {
            let (a, b) = (&r.perf[i - 1], &r.perf[i]);
            draw_line(px(i - 1), pyu(a.units), px(i), pyu(b.units), 2.0, BLUE);
            draw_line(px(i - 1), pyf(a.low1), px(i), pyf(b.low1), 1.5, BAD);
            draw_line(px(i - 1), pyf(a.fps), px(i), pyf(b.fps), 3.0, ACCENT);
        }
        ui.text("FPS", gx + 50.0, gy + 22.0, 16, ACCENT);
        ui.text("1% low", gx + 100.0, gy + 22.0, 16, BAD);
        ui.text(&format!("юниты (до {:.0})", maxu), gx + 170.0, gy + 22.0, 16, BLUE);
        ui.text("минуты игры →", gx + gw - 130.0, gy + gh - 8.0, 14, DIM);
    } else {
        ui.wrap("В журнале нет минутных строк монитора NAPF|PERF2 — включите свой монитор FPS в миссии, чтобы увидеть график.", gx + 20.0, gy + 40.0, gw - 40.0, 17, DIM);
    }
    let sx = gx + gw + 20.0;
    let sw = w - gw - 20.0;
    draw_rectangle(sx, gy, sw, gh, PANEL);
    ui.text("Выводы", sx + 16.0, gy + 30.0, 20, ACCENT);
    let mut yy = gy + 60.0;
    for s in &app.plan.perf_summary {
        yy = ui.wrap(s, sx + 16.0, yy, sw - 32.0, 16, TXT) + 8.0;
    }
    let yy2 = gy + gh + 26.0;
    ui.wrap("Главный поток тратит время на каждого юнита ИИ и на каждую ошибку скрипта. Самые сильные рычаги: перенести ИИ на headless-клиент, держать дальний ИИ в «динамической симуляции» (ваш мод это уже делает) и исправить повторяющиеся ошибки скриптов.", x, yy2, w, 16, DIM);
}

/// Writes the balancer addon and (for a local server) its server.cfg into app/out, then
/// builds the process list. With `dry` nothing is started.
fn prepare_launch(app: &mut App, dry: bool) -> Result<Vec<launcher::Spec>, String> {
    let game = app.scan.game_dir.clone().ok_or("папка Arma 3 не найдена")?;
    let preset = app.presets.get(app.preset_i).cloned().ok_or("пресеты лаунчера не найдены")?;
    if preset.mods.is_empty() {
        return Err("в пресете нет найденных модов".into());
    }
    let out = plan::out_dir();
    pbo::write_balancer(&out).map_err(|e| format!("аддон: {}", e))?;
    let mission = app.missions.get(app.mission_i).cloned();
    // Both modes run the launcher's own local server (a menu-hosted game kicks the HCs).
    let template = if app.mode == launcher::Mode::Dedicated { Some(mission.as_ref().ok_or("нет сценария для сервера")?.template.clone()) } else { None };
    {
        let dir = out.join("launcher");
        std::fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
        let remote = launcher::remote_hcs(&out);
        std::fs::write(dir.join("server.cfg"), launcher::server_cfg(&game, template.as_deref(), &remote)).map_err(|e| e.to_string())?;
    }
    let opts = launcher::Options { mode: app.mode, hc_count: app.hc_count, split: app.split, balancer: app.balancer };
    let specs = launcher::plan(&game, &out, &preset, mission.as_ref(), &opts, app.plan.layout.threads);
    let text: String = specs.iter().map(launcher::describe).collect();
    let dir = out.join("launcher");
    let _ = std::fs::create_dir_all(&dir);
    let name = if app.mode == launcher::Mode::Dedicated { "plan_dedicated.txt" } else { "plan_host.txt" };
    let _ = std::fs::write(dir.join(name), text);
    if !dry {
        // The server makes this folder only when BattlEye runs, i.e. when it ignored our server.cfg.
        let _ = std::fs::remove_dir_all(out.join("profiles").join("server").join("BattlEye"));
        app.session = Some(launcher::Session::start(specs.clone(), app.mode, get_time()));
    }
    Ok(specs)
}

fn toggle(ui: &Ui, label: &str, on: bool, x: f32, y: f32, w: f32) -> bool {
    button(ui, label, x, y, w, 34.0, on)
}

fn launcher_tab(app: &mut App, ui: &Ui, x: f32, y: f32, w: f32) {
    let lw = 560.0;
    let running = app.session.is_some();
    // Preset
    draw_rectangle(x, y, lw, 86.0, PANEL);
    ui.text("Пресет модов (из официального лаунчера)", x + 14.0, y + 22.0, 16, DIM);
    if button(ui, "<", x + 14.0, y + 34.0, 34.0, 34.0, false) && !running && !app.presets.is_empty() {
        app.preset_i = (app.preset_i + app.presets.len() - 1) % app.presets.len();
    }
    if button(ui, ">", x + lw - 48.0, y + 34.0, 34.0, 34.0, false) && !running && !app.presets.is_empty() {
        app.preset_i = (app.preset_i + 1) % app.presets.len();
    }
    if app.preset_i != app.synced_preset {
        sync_mission(app);
    }
    match app.presets.get(app.preset_i) {
        Some(p) => {
            ui.text(&p.name, x + 60.0, y + 52.0, 20, TXT);
            let info = format!("модов {} · не найдено {}{}", p.mods.len(), p.missing.len(), if p.dlc.is_empty() { String::new() } else { format!(" · DLC {}", p.dlc.join(",")) });
            ui.text(&info, x + 60.0, y + 76.0, 15, if p.missing.is_empty() { OK } else { BAD });
        }
        None => ui.text("Пресеты лаунчера не найдены", x + 60.0, y + 56.0, 18, BAD),
    }

    // Mode
    let my = y + 100.0;
    ui.text("Как играть", x, my + 4.0, 16, DIM);
    let half = (lw - 10.0) / 2.0;
    if toggle(ui, "Хост: сценарий в игре", app.mode == launcher::Mode::HostInGame, x, my + 14.0, half) && !running {
        app.mode = launcher::Mode::HostInGame;
    }
    if toggle(ui, "Сервер: сценарий сразу", app.mode == launcher::Mode::Dedicated, x + half + 10.0, my + 14.0, half) && !running {
        app.mode = launcher::Mode::Dedicated;
    }

    // Scenario
    let sy = my + 64.0;
    let rows = 7usize;
    draw_rectangle(x, sy, lw, 30.0 + rows as f32 * 28.0, PANEL);
    if app.mode == launcher::Mode::HostInGame {
        ui.text("Сценарий", x + 14.0, sy + 22.0, 16, DIM);
        let y2 = ui.wrap("Лаунчер сам поднимает хост в фоне (сервер на своём ядре) и подключает к нему игру и HC. Вы попадаете на экран выбора сценария и выбираете миссию, как при обычном хосте, а HC займут слоты Headless Client.", x + 14.0, sy + 52.0, lw - 28.0, 16, TXT);
        ui.wrap("Почему не хост из меню игры: такой хост выкидывает второй вход с того же Steam-аккаунта («failed Steam checks: Invalid ticket» в журнале HC), а сервер со списком headlessClients пускает HC.", x + 14.0, y2 + 8.0, lw - 28.0, 15, DIM);
    } else {
        ui.text("Сценарий для сервера ([HC] = есть слот HC)", x + 14.0, sy + 22.0, 16, DIM);
        if button(ui, "↑", x + lw - 80.0, sy + 4.0, 30.0, 24.0, false) {
            app.mission_top = app.mission_top.saturating_sub(1);
        }
        if button(ui, "↓", x + lw - 44.0, sy + 4.0, 30.0, 24.0, false) && app.mission_top + rows < app.missions.len() {
            app.mission_top += 1;
        }
        let (mx, mys) = mouse_position();
        for (k, m) in app.missions.iter().enumerate().skip(app.mission_top).take(rows) {
            let ry = sy + 32.0 + (k - app.mission_top) as f32 * 28.0;
            let sel = k == app.mission_i;
            if sel {
                draw_rectangle(x + 6.0, ry, lw - 12.0, 26.0, PANEL2);
            }
            if !running && is_mouse_button_pressed(MouseButton::Left) && mx > x && mx < x + lw && mys > ry && mys < ry + 26.0 {
                app.mission_i = k;
            }
            let label = format!("{} {}{}", if m.has_hc { "[HC]" } else { "     " }, m.template, if m.from_mod { "  (из мода, server.cfg)" } else { "" });
            ui.text(&label, x + 14.0, ry + 19.0, 16, if sel { ACCENT } else if m.has_hc { TXT } else { DIM });
        }
    }

    // Options
    let oy = sy + 40.0 + rows as f32 * 28.0;
    let third = (lw - 20.0) / 3.0;
    if toggle(ui, &format!("HC клиентов: {}", app.hc_count), true, x, oy, third) && !running {
        // 0 → 1 → 2 → 3 → 0: ноль — когда весь ИИ считают HC на других машинах.
        app.hc_count = (app.hc_count + 1) % 4;
    }
    if toggle(ui, &format!("Ядра: {}", if app.split { "разделить" } else { "общие" }), app.split, x + third + 10.0, oy, third) && !running {
        app.split = !app.split;
    }
    if toggle(ui, &format!("Балансир ИИ: {}", if app.balancer { "вкл" } else { "выкл" }), app.balancer, x + 2.0 * (third + 10.0), oy, third) && !running {
        app.balancer = !app.balancer;
    }

    // Launch buttons
    let by = oy + 50.0;
    if !running {
        if button(ui, "ЗАПУСК", x, by, lw, 54.0, true) {
            match prepare_launch(app, false) {
                Ok(s) => app.launch_msg = format!("Запущено. Процессов в плане: {}.", s.len()),
                Err(e) => app.launch_msg = format!("Не запущено: {}", e),
            }
        }
    } else {
        let now = get_time();
        if button(ui, "Перезапустить HC", x, by, (lw - 20.0) / 3.0, 54.0, false) {
            if let Some(s) = app.session.as_mut() {
                s.restart_hcs(now);
            }
        }
        if button(ui, "Остановить HC", x + (lw - 20.0) / 3.0 + 10.0, by, (lw - 20.0) / 3.0, 54.0, false) {
            if let Some(s) = app.session.as_mut() {
                s.stop_hcs();
            }
        }
        if button(ui, "Остановить всё", x + 2.0 * ((lw - 20.0) / 3.0 + 10.0), by, (lw - 20.0) / 3.0, 54.0, false) {
            if let Some(s) = app.session.as_mut() {
                s.stop_all();
            }
            app.session = None;
        }
    }
    ui.text(&app.launch_msg, x, by + 78.0, 16, DIM);

    // Right column: processes
    let rx = x + lw + 24.0;
    let rw = w - lw - 24.0;
    draw_rectangle(rx, y, rw, 560.0, PANEL);
    ui.text("Процессы", rx + 16.0, y + 28.0, 20, ACCENT);
    let opts = launcher::Options { mode: app.mode, hc_count: app.hc_count, split: app.split, balancer: app.balancer };
    let preview: Vec<launcher::Spec> = match (&app.session, app.scan.game_dir.as_ref(), app.presets.get(app.preset_i)) {
        (None, Some(g), Some(p)) => launcher::plan(g, &plan::out_dir(), p, app.missions.get(app.mission_i), &opts, app.plan.layout.threads),
        _ => Vec::new(),
    };
    let mut ry = y + 56.0;
    let now = get_time();
    let rows: Vec<(String, String, Color, u64, Option<String>)> = if let Some(s) = &app.session {
        s.procs
            .iter()
            .map(|p| {
                let (st, c) = match &p.state {
                    launcher::PState::Waiting => (
                        format!("старт через {:.0} с", (p.spec.wait_for_host.unwrap_or(0.0) - (now - s.t0)).max(0.0)),
                        BLUE,
                    ),
                    launcher::PState::Running(c) => {
                        let phase = match p.log.as_ref().map(|l| l.0) {
                            Some(launcher::HcLog::InMission) => " · в миссии, забирает ИИ",
                            Some(launcher::HcLog::Loading) => " · загружает моды / подключается",
                            _ => "",
                        };
                        let up = if p.spec.wait_for_host.is_none() && s.host_seen.is_some() { " · порт 2302 открыт" } else { "" };
                        (format!("работает · pid {} · {:.0} с{}{}", c.id(), now - p.started.unwrap_or(now), phase, up), OK)
                    }
                    launcher::PState::Exited(m) if p.retry_at.is_some() => (format!("{} · повтор через {:.0} с (попытка {})", m, (p.retry_at.unwrap() - now).max(0.0), p.attempts + 1), BLUE),
                    launcher::PState::Exited(m) => (m.clone(), if m.contains("Steam") || m.contains("выкинут") { BAD } else { DIM }),
                    launcher::PState::Failed(e) => (format!("ошибка: {}", e), BAD),
                };
                (p.spec.role.clone(), st, c, p.spec.mask, p.log.as_ref().map(|l| l.1.clone()))
            })
            .collect()
    } else {
        preview.iter().map(|s| (s.role.clone(), match s.wait_for_host { Some(d) => format!("запустится через {:.0} с после старта", d), None => "запустится сразу".into() }, DIM, s.mask, None)).collect()
    };
    for (role, st, c, mask, prof) in rows {
        draw_rectangle(rx + 12.0, ry, rw - 24.0, 74.0, PANEL2);
        draw_rectangle(rx + 12.0, ry, 4.0, 74.0, c);
        ui.text(&role, rx + 26.0, ry + 24.0, 18, TXT);
        let ms = if mask == !0u64 { "все ядра".to_string() } else { format!("ядра: маска {:X}", mask) };
        ui.text(&ms, rx + rw - ui.width(&ms, 15) - 26.0, ry + 24.0, 15, DIM);
        ui.text(&st, rx + 26.0, ry + 46.0, 16, c);
        if role.starts_with("HC") {
            let tail = prof.clone().unwrap_or_else(|| "последняя строка журнала HC появится после запуска".into());
            ui.text(&tail.chars().take(90).collect::<String>(), rx + 26.0, ry + 66.0, 13, DIM);
        }
        ry += 82.0;
    }
    if app.session.as_ref().map(|s| s.config_ignored).unwrap_or(false) {
        ui.wrap("Сервер запустился без настроек лаунчера (включился BattlEye) — HC и игру он не пустит. Нажмите «Остановить всё» и пришлите журнал сервера из папки out\\profiles\\server.", rx + 16.0, ry + 4.0, rw - 32.0, 16, BAD);
        ry += 60.0;
    }
    // Удалённые HC (out/launcher/remote_hc.txt) занимают имена после локальных; вес — по имени.
    let remote = launcher::remote_hcs(&plan::out_dir());
    if !remote.is_empty() {
        let weights = pbo::hc_weights(&plan::out_dir());
        let weight = |n: &str| weights.iter().find(|(k, _)| k.eq_ignore_ascii_case(n)).map(|(_, w)| *w).unwrap_or(1.0);
        let list: Vec<String> = launcher::remote_names(app.hc_count, &remote).iter().map(|(n, ip)| format!("{} — {} (вес {})", n, ip, weight(n))).collect();
        let local: Vec<String> = (1..=app.hc_count).map(|i| { let n = format!("HC{:02}", i); format!("{} (вес {})", n, weight(&n)) }).collect();
        let hint = format!(
            "Удалённые HC: {}. Запускайте их на тех машинах с этим именем (Start-HC2.cmd -Name …). Локальные: {}.",
            list.join("; "),
            if local.is_empty() { "нет".to_string() } else { local.join(", ") }
        );
        ry = ui.wrap(&hint, rx + 16.0, ry + 14.0, rw - 32.0, 15, BLUE);
    }
    let note_y = (ry + 10.0).max(y + 400.0);
    ui.wrap(
        "Балансир ИИ — маленький серверный аддон (собирается лаунчером в папке out). Раз в 20 с он передаёт группы ИИ старше 30 с с сервера на наименее загруженный HC. Не трогает группы игроков и БПЛА; в Antistasi выключается сам — там свой перенос на HC.",
        rx + 16.0, note_y, rw - 32.0, 15, DIM,
    );
}

fn save(app: &mut App) {
    match plan::write_files(&app.plan) {
        Ok(v) => {
            app.status = format!("Сохранено {} файла(ов) в {}", v.len(), plan::out_dir().display());
            app.saved = true;
        }
        Err(e) => {
            app.status = format!("Не удалось сохранить: {}", e);
            app.saved = false;
        }
    }
}

fn load_font() -> Option<Font> {
    for p in [r"C:\Windows\Fonts\segoeui.ttf", r"C:\Windows\Fonts\arial.ttf", "/System/Library/Fonts/Supplemental/Arial.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"] {
        if let Ok(b) = std::fs::read(p) {
            if let Ok(f) = load_ttf_font_from_bytes(&b) {
                return Some(f);
            }
        }
    }
    None
}

#[macroquad::main(window_conf)]
async fn main() {
    let shot = arg_after("--screenshot");
    let test = arg_after("--self-test");
    let quiet = shot.is_some() || test.is_some();

    let ui = Ui { font: load_font() };
    let scan = scan::scan();
    let plan = plan::build(&scan);
    let start_tab = arg_after("--tab").and_then(|s| s.parse::<usize>().ok()).map(|n| n.clamp(1, 6) - 1).unwrap_or(0);
    let presets = launcher::list_presets();
    let missions = scan.game_dir.as_ref().map(|g| launcher::list_missions(g)).unwrap_or_default();
    let mut app = App {
        scan, plan, tab: start_tab,
        status: "Готово: прочитаны настройки и журнал игры (только чтение).".into(), saved: false,
        presets, missions, preset_i: 0, mission_i: 0, mission_top: 0, synced_preset: usize::MAX,
        mode: launcher::Mode::HostInGame, hc_count: 1, split: true, balancer: true,
        session: None, launch_msg: String::new(),
    };
    // Сразу открываем пресет War Kit, если он есть, и выбираем миссию его версии.
    if let Some(i) = app.presets.iter().position(|p| p.name.contains("WarKit")) {
        app.preset_i = i;
    }
    sync_mission(&mut app);

    let mut frame = 0u32;
    let mut log: Vec<(String, bool, String)> = Vec::new();
    let mut panels_seen = 0usize;
    let mut tabs_seen = [false; 6];
    loop {
        if quiet && frame == 1 {
            win::lower(TITLE);
        }
        if !quiet {
            for (i, k) in [KeyCode::Key1, KeyCode::Key2, KeyCode::Key3, KeyCode::Key4, KeyCode::Key5, KeyCode::Key6].iter().enumerate() {
                if is_key_pressed(*k) {
                    app.tab = i;
                }
            }
            if is_key_pressed(KeyCode::S) {
                save(&mut app);
            }
        }
        if let Some(_) = &test {
            // Scripted input: walk through every tab like a person pressing 1..5.
            app.tab = ((frame / 16) as usize).min(5);
        }
        if let Some(s) = app.session.as_mut() {
            s.update(get_time());
        }
        let panels = draw(&mut app, &ui);
        panels_seen = panels_seen.max(panels);
        tabs_seen[app.tab] = true;
        frame += 1;

        if let Some(path) = &shot {
            if frame == 120 {
                save_screenshot(path);
                break;
            }
        }
        if let Some(path) = &test {
            if frame == 110 {
                // move: the tool "moves" through the person's setup: hardware + game files read.
                let r = app.scan.rpt.as_ref();
                log.push((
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
                // act: the main action — build the plan and write the launch files.
                save(&mut app);
                let files_ok = app.plan.files.iter().all(|(n, _)| plan::out_dir().join(n).exists());
                // Launcher dry run for both modes: commands are prepared and checked, nothing is started.
                let mut lines = Vec::new();
                let mut launch_ok = !app.presets.is_empty();
                for mode in [launcher::Mode::HostInGame, launcher::Mode::Dedicated] {
                    app.mode = mode;
                    match prepare_launch(&mut app, true) {
                        Ok(specs) => {
                            let hc = specs.iter().filter(|s| s.role.starts_with("HC")).count();
                            let hc_ok = specs.iter().filter(|s| s.role.starts_with("HC")).all(|s| s.args.iter().any(|a| a == "-client") && s.args.iter().any(|a| a.starts_with("-connect=")) && s.wait_for_host.is_some());
                            launch_ok &= hc >= 1 && hc_ok;
                            lines.push(format!("{:?}: процессов {}, HC {}", mode, specs.len(), hc));
                        }
                        Err(e) => {
                            launch_ok = false;
                            lines.push(format!("{:?}: {}", mode, e));
                        }
                    }
                }
                app.mode = launcher::Mode::HostInGame;
                let pbo_ok = pbo::verify_pbo(&plan::out_dir().join("@A3Opt_HC").join("addons").join("a3opt_hc.pbo"))
                    .map(|n| n.contains(&"config.cpp".to_string()) && n.contains(&"fn_init.sqf".to_string()))
                    .unwrap_or(false);
                let mods = app.presets.first().map(|p| p.mods.len()).unwrap_or(0);
                log.push((
                    "act".into(),
                    app.saved && files_ok && launch_ok && pbo_ok && mods > 0,
                    format!(
                        "пресет «{}»: модов {}; {}; аддон-балансировщик собран и проверен: {}; (игра не запускалась — пробный прогон)",
                        app.presets.first().map(|p| p.name.clone()).unwrap_or_default(),
                        mods,
                        lines.join("; "),
                        if pbo_ok { "да" } else { "нет" }
                    ),
                ));
                log.push((
                    "hud".into(),
                    panels_seen >= 4 && tabs_seen.iter().all(|t| *t),
                    format!("нарисованы шапка, вкладки, содержимое и строка состояния; открыто вкладок {}/6", tabs_seen.iter().filter(|t| **t).count()),
                ));
                let steps: Vec<String> = log
                    .iter()
                    .map(|(s, p, d)| format!("{{\"step\": \"{}\", \"passed\": {}, \"detail\": \"{}\"}}", s, p, d.replace('\\', "/").replace('"', "'")))
                    .collect();
                let json = format!("{{\"version\": 1, \"steps\": [{}]}}\n", steps.join(", "));
                if let Some(dir) = std::path::Path::new(path).parent() {
                    let _ = std::fs::create_dir_all(dir);
                }
                let _ = std::fs::write(path, json);
                break;
            }
        }
        next_frame().await;
    }
}

/// Пресет с меткой версии («… v20 …») выбирает миссию этой же версии (шаблон вида *_v20.Карта).
fn sync_mission(app: &mut App) {
    app.synced_preset = app.preset_i;
    let Some(p) = app.presets.get(app.preset_i) else { return };
    let ver = p.name.split(|c: char| !(c.is_ascii_alphanumeric())).find(|w| {
        w.len() > 1 && w.starts_with('v') && w[1..].chars().all(|c| c.is_ascii_digit())
    });
    let Some(ver) = ver else { return };
    let tag = format!("_{}.", ver);
    if let Some(i) = app.missions.iter().position(|m| m.template.contains(&tag)) {
        app.mission_i = i;
        app.mission_top = i.saturating_sub(3);
    }
}
