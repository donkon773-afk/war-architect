// Мелкие элементы интерфейса поверх macroquad (immediate mode): текст, кнопки, галочки,
// переключатель ‹ ›, поля ввода текста и чисел.
use macroquad::prelude::*;
use std::cell::{Cell, RefCell};

pub const BG: Color = Color::new(0.09, 0.10, 0.11, 1.0);
pub const PANEL: Color = Color::new(0.14, 0.15, 0.16, 1.0);
pub const PANEL2: Color = Color::new(0.18, 0.19, 0.20, 1.0);
pub const ACCENT: Color = Color::new(0.80, 0.62, 0.22, 1.0); // военный песочный
pub const TXT: Color = Color::new(0.90, 0.90, 0.88, 1.0);
pub const DIM: Color = Color::new(0.62, 0.63, 0.62, 1.0);
pub const OK: Color = Color::new(0.45, 0.75, 0.40, 1.0);
pub const BAD: Color = Color::new(0.85, 0.38, 0.32, 1.0);
pub const BLUE: Color = Color::new(0.38, 0.60, 0.85, 1.0);
pub const LINE: Color = Color::new(0.3, 0.3, 0.3, 1.0);

/// Номер поля ввода по его названию (FNV-1a).
pub fn id(s: &str) -> u64 {
    let mut h = 0xcbf2_9ce4_8422_2325u64;
    for b in s.bytes() {
        h = (h ^ b as u64).wrapping_mul(0x0000_0100_0000_01b3);
    }
    h | 1
}

pub struct Field<'a> {
    /// Показывать точки вместо текста, пока поле не в фокусе (пароли).
    pub secret: bool,
    pub max_len: usize,
    pub filter: fn(char) -> bool,
    pub placeholder: &'a str,
    /// Красная рамка: значение не годится.
    pub bad: bool,
}

pub fn any_char(c: char) -> bool {
    !c.is_control()
}
pub fn ip_char(c: char) -> bool {
    c.is_ascii_digit() || c == '.'
}
pub fn name_char(c: char) -> bool {
    c.is_ascii_alphanumeric() || c == '_'
}
pub fn int_char(c: char) -> bool {
    c.is_ascii_digit() || c == '-'
}
pub fn float_char(c: char) -> bool {
    c.is_ascii_digit() || c == '.' || c == '-'
}

impl Default for Field<'_> {
    fn default() -> Self {
        Field { secret: false, max_len: 64, filter: any_char, placeholder: "", bad: false }
    }
}

pub struct Ui {
    pub font: Option<Font>,
    /// Без ввода: снимок экрана или самопроверка.
    pub quiet: bool,
    focus: Cell<u64>,
    buf: RefCell<String>,
    typed: RefCell<Vec<char>>,
    paste: RefCell<Option<String>>,
    backspace: Cell<bool>,
    done: Cell<bool>,
    pressed: Cell<bool>,
    claimed: Cell<bool>,
    bs_next: Cell<f64>,
    wheel: Cell<f32>,
}

impl Ui {
    pub fn new(font: Option<Font>, quiet: bool) -> Ui {
        Ui {
            font,
            quiet,
            focus: Cell::new(0),
            buf: RefCell::new(String::new()),
            typed: RefCell::new(Vec::new()),
            paste: RefCell::new(None),
            backspace: Cell::new(false),
            done: Cell::new(false),
            pressed: Cell::new(false),
            claimed: Cell::new(false),
            bs_next: Cell::new(0.0),
            wheel: Cell::new(0.0),
        }
    }

    /// Собирает ввод кадра. Вызывается до рисования.
    pub fn begin_frame(&self) {
        let mut t = self.typed.borrow_mut();
        t.clear();
        while let Some(c) = get_char_pressed() {
            if !c.is_control() && (c as u32) < 0xE000 {
                t.push(c);
            }
        }
        let now = get_time();
        let mut bs = false;
        if is_key_pressed(KeyCode::Backspace) {
            bs = true;
            self.bs_next.set(now + 0.45);
        } else if is_key_down(KeyCode::Backspace) && now >= self.bs_next.get() {
            bs = true;
            self.bs_next.set(now + 0.04);
        }
        self.backspace.set(bs);
        self.done.set(is_key_pressed(KeyCode::Enter) || is_key_pressed(KeyCode::KpEnter) || is_key_pressed(KeyCode::Tab) || is_key_pressed(KeyCode::Escape));
        let ctrl = is_key_down(KeyCode::LeftControl) || is_key_down(KeyCode::RightControl);
        *self.paste.borrow_mut() = if ctrl && is_key_pressed(KeyCode::V) && self.focus.get() != 0 { macroquad::miniquad::window::clipboard_get() } else { None };
        if ctrl {
            t.clear();
        }
        self.pressed.set(!self.quiet && is_mouse_button_pressed(MouseButton::Left));
        self.claimed.set(false);
        self.wheel.set(if self.quiet { 0.0 } else { mouse_wheel().1 });
    }

    /// Снимает фокус по щелчку мимо полей и по Enter/Tab/Esc. Вызывается после рисования.
    pub fn end_frame(&self) {
        if (self.pressed.get() && !self.claimed.get()) || self.done.get() {
            self.focus.set(0);
        }
    }

    /// Идёт ввод в поле: горячие клавиши (1–9, S) в это время не работают.
    pub fn typing(&self) -> bool {
        self.focus.get() != 0
    }

    pub fn clicked(&self) -> bool {
        self.pressed.get()
    }

    /// Прокрутка колесом, если указатель в прямоугольнике: −1 вверх, +1 вниз, 0 — нет.
    pub fn scroll_in(&self, x: f32, y: f32, w: f32, h: f32) -> i32 {
        let wh = self.wheel.get();
        if wh == 0.0 || !self.hover(x, y, w, h) {
            return 0;
        }
        if wh > 0.0 {
            -1
        } else {
            1
        }
    }

    pub fn hover(&self, x: f32, y: f32, w: f32, h: f32) -> bool {
        if self.quiet {
            return false;
        }
        let (mx, my) = mouse_position();
        mx >= x && mx <= x + w && my >= y && my <= y + h
    }

    pub fn text(&self, s: &str, x: f32, y: f32, size: u16, c: Color) {
        draw_text_ex(s, x, y, TextParams { font: self.font.as_ref(), font_size: size, color: c, ..Default::default() });
    }

    pub fn width(&self, s: &str, size: u16) -> f32 {
        measure_text(s, self.font.as_ref(), size, 1.0).width
    }

    /// Обрезает строку многоточием под ширину.
    pub fn fit(&self, s: &str, w: f32, size: u16) -> String {
        if self.width(s, size) <= w {
            return s.to_string();
        }
        let mut out: String = s.to_string();
        while !out.is_empty() && self.width(&format!("{}…", out), size) > w {
            out.pop();
        }
        format!("{}…", out)
    }

    /// Текст с переносом по словам; возвращает y после последней строки.
    pub fn wrap(&self, s: &str, x: f32, y: f32, w: f32, size: u16, c: Color) -> f32 {
        self.wrap_n(s, x, y, w, size, c, usize::MAX)
    }

    /// То же, но не больше `max_lines` строк (последняя обрезается многоточием).
    pub fn wrap_n(&self, s: &str, x: f32, mut y: f32, w: f32, size: u16, c: Color, max_lines: usize) -> f32 {
        let lh = size as f32 * 1.3;
        let mut lines: Vec<String> = Vec::new();
        let mut line = String::new();
        for word in s.split_whitespace() {
            let test = if line.is_empty() { word.to_string() } else { format!("{} {}", line, word) };
            if self.width(&test, size) > w && !line.is_empty() {
                lines.push(std::mem::take(&mut line));
                line = word.to_string();
            } else {
                line = test;
            }
        }
        if !line.is_empty() {
            lines.push(line);
        }
        if lines.len() > max_lines {
            let rest = lines[max_lines - 1..].join(" ");
            lines.truncate(max_lines - 1);
            lines.push(self.fit(&rest, w, size));
        }
        for l in &lines {
            self.text(l, x, y, size, c);
            y += lh;
        }
        y
    }

    pub fn button(&self, label: &str, x: f32, y: f32, w: f32, h: f32, active: bool) -> bool {
        self.button_s(label, x, y, w, h, active, 18)
    }

    pub fn button_s(&self, label: &str, x: f32, y: f32, w: f32, h: f32, active: bool, size: u16) -> bool {
        let hover = self.hover(x, y, w, h);
        let col = if active { ACCENT } else if hover { PANEL2 } else { PANEL };
        draw_rectangle(x, y, w, h, col);
        draw_rectangle_lines(x, y, w, h, 1.0, if active { ACCENT } else { LINE });
        let label = self.fit(label, w - 8.0, size);
        let tw = self.width(&label, size);
        self.text(&label, x + (w - tw) / 2.0, y + h / 2.0 + size as f32 / 3.0, size, if active { BG } else { TXT });
        hover && self.pressed.get()
    }

    /// Галочка с подписью «вкл/выкл» справа. true — значение изменилось.
    pub fn checkbox(&self, v: &mut bool, x: f32, y: f32, h: f32, labels: Option<(&str, &str)>) -> bool {
        let s = 22.0f32.min(h);
        let by = y + (h - s) / 2.0;
        let w = s + labels.map(|_| 70.0).unwrap_or(0.0);
        let hover = self.hover(x, by, w, s);
        draw_rectangle(x, by, s, s, if hover { PANEL2 } else { BG });
        draw_rectangle_lines(x, by, s, s, 1.0, if *v { ACCENT } else { LINE });
        if *v {
            draw_rectangle(x + 5.0, by + 5.0, s - 10.0, s - 10.0, ACCENT);
        }
        if let Some((on, off)) = labels {
            self.text(if *v { on } else { off }, x + s + 8.0, by + s - 5.0, 15, if *v { TXT } else { DIM });
        }
        if hover && self.pressed.get() {
            *v = !*v;
            return true;
        }
        false
    }

    /// Переключатель «‹ значение ›»: −1 / +1 по стрелкам, +1 по щелчку на значении.
    pub fn cycle(&self, text: &str, x: f32, y: f32, w: f32, h: f32, marked: bool) -> i32 {
        let bw = h.min(30.0);
        let mut d = 0;
        if self.button_s("‹", x, y, bw, h, false, 18) {
            d = -1;
        }
        if self.button_s("›", x + w - bw, y, bw, h, false, 18) {
            d = 1;
        }
        let (mx, mw) = (x + bw + 2.0, w - 2.0 * bw - 4.0);
        let hover = self.hover(mx, y, mw, h);
        draw_rectangle(mx, y, mw, h, if hover { PANEL2 } else { BG });
        draw_rectangle_lines(mx, y, mw, h, 1.0, LINE);
        let t = self.fit(text, mw - 10.0, 15);
        let tw = self.width(&t, 15);
        self.text(&t, mx + (mw - tw) / 2.0, y + h / 2.0 + 5.0, 15, if marked { ACCENT } else { TXT });
        if hover && self.pressed.get() {
            d = 1;
        }
        d
    }

    fn field_edit(&self, fid: u64, s: &mut String, x: f32, y: f32, w: f32, h: f32, f: &Field) -> bool {
        if self.pressed.get() && self.hover(x, y, w, h) {
            self.focus.set(fid);
            self.claimed.set(true);
            *self.buf.borrow_mut() = s.clone();
        }
        let focused = self.focus.get() == fid;
        if focused {
            let mut b = self.buf.borrow_mut();
            let mut push = |c: char, b: &mut String| {
                if (f.filter)(c) && b.chars().count() < f.max_len {
                    b.push(c);
                }
            };
            for c in self.typed.borrow().iter() {
                push(*c, &mut b);
            }
            if let Some(p) = self.paste.borrow().as_ref() {
                for c in p.trim().chars() {
                    push(c, &mut b);
                }
            }
            if self.backspace.get() {
                b.pop();
            }
            *s = b.clone();
        }
        focused
    }

    fn field_draw(&self, shown: &str, focused: bool, x: f32, y: f32, w: f32, h: f32, f: &Field) {
        draw_rectangle(x, y, w, h, if focused { PANEL2 } else { BG });
        draw_rectangle_lines(x, y, w, h, if focused { 2.0 } else { 1.0 }, if f.bad { BAD } else if focused { ACCENT } else { LINE });
        let ty = y + h / 2.0 + 5.0;
        if shown.is_empty() && !focused {
            self.text(&self.fit(f.placeholder, w - 14.0, 14), x + 8.0, ty, 14, DIM);
            return;
        }
        let mut t: String = if f.secret && !focused { "•".repeat(shown.chars().count().min(24)) } else { shown.to_string() };
        if focused && (get_time() * 2.0) as i64 % 2 == 0 {
            t.push('|');
        }
        // Длинный текст показывается хвостом, чтобы был виден курсор.
        while self.width(&t, 16) > w - 14.0 && t.chars().count() > 1 {
            t.remove(0);
        }
        self.text(&t, x + 8.0, ty, 16, TXT);
    }

    /// Поле ввода текста; значение меняется сразу при наборе. true — изменилось.
    pub fn text_field(&self, fid: u64, value: &mut String, x: f32, y: f32, w: f32, h: f32, f: &Field) -> bool {
        let before = value.clone();
        let focused = self.field_edit(fid, value, x, y, w, h, f);
        self.field_draw(value, focused, x, y, w, h, f);
        *value != before
    }

    /// Поле ввода числа: значение применяется, как только набранное разбирается и попадает в [min, max];
    /// иначе рамка красная, а прежнее значение остаётся.
    pub fn num_field<T>(&self, fid: u64, value: &mut T, min: T, max: T, x: f32, y: f32, w: f32, h: f32) -> bool
    where
        T: std::str::FromStr + std::fmt::Display + PartialOrd + Copy,
    {
        let was_focused = self.focus.get() == fid;
        let mut s = if was_focused { self.buf.borrow().clone() } else { value.to_string() };
        let fld = Field { max_len: 14, filter: float_char, ..Default::default() };
        let focused = self.field_edit(fid, &mut s, x, y, w, h, &fld);
        let parsed = s.trim().parse::<T>().ok().filter(|v| *v >= min && *v <= max);
        let mut changed = false;
        if focused {
            if let Some(v) = parsed {
                if v != *value {
                    *value = v;
                    changed = true;
                }
            }
        }
        let shown = if focused { s } else { value.to_string() };
        self.field_draw(&shown, focused, x, y, w, h, &Field { bad: focused && parsed.is_none(), ..fld });
        changed
    }
}

pub fn load_font() -> Option<Font> {
    for p in [r"C:\Windows\Fonts\segoeui.ttf", r"C:\Windows\Fonts\arial.ttf", "/System/Library/Fonts/Supplemental/Arial.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"] {
        if let Ok(b) = std::fs::read(p) {
            if let Ok(f) = load_ttf_font_from_bytes(&b) {
                return Some(f);
            }
        }
    }
    None
}
