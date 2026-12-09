// Параметры миссии: читает description.ext (из PBO или распакованной папки), раскрывает #include
// внутри миссии и разбирает class Params. Плюс необязательный a3opt_scenario.json — группы параметров.
// Только чтение: файлы миссий не меняются.
use crate::pbo_read::Pbo;
use serde::Deserialize;
use std::collections::BTreeMap;
use std::path::{Path, PathBuf};

/// Откуда брать файлы миссии. Путь — относительный, с любыми слэшами и регистром.
pub trait Source {
    fn read(&self, path: &str) -> Option<Vec<u8>>;
}

impl Source for Pbo {
    fn read(&self, path: &str) -> Option<Vec<u8>> {
        self.read_file(path).and_then(|r| r.ok())
    }
}

/// Распакованная миссия (папка MPMissions\имя.карта).
pub struct DirSource(pub PathBuf);

impl Source for DirSource {
    fn read(&self, path: &str) -> Option<Vec<u8>> {
        let mut p = self.0.clone();
        for part in path.split(|c| c == '\\' || c == '/').filter(|s| !s.is_empty()) {
            if part == ".." {
                return None;
            }
            p.push(part);
        }
        std::fs::read(p).ok()
    }
}

/// Файлы в памяти (тесты).
pub struct MemSource(pub Vec<(String, Vec<u8>)>);

impl Source for MemSource {
    fn read(&self, path: &str) -> Option<Vec<u8>> {
        let n = crate::pbo_read::norm(path);
        self.0.iter().find(|(k, _)| crate::pbo_read::norm(k) == n).map(|(_, v)| v.clone())
    }
}

#[derive(Clone, Debug, PartialEq)]
pub struct Param {
    pub name: String,
    pub title: String,
    /// Числа как записаны в миссии («0», «0.5», «-1») — так же пишутся в server.cfg.
    pub values: Vec<String>,
    pub texts: Vec<String>,
    pub default: String,
    pub default_index: Option<usize>,
}

/// Запись a3opt_scenario.json: [{"group": "Время и погода", "params": ["SX_timeMult"], "note": "…"}].
#[derive(Clone, Debug, Default, PartialEq, Deserialize)]
#[serde(default)]
pub struct Group {
    pub group: String,
    pub params: Vec<String>,
    pub note: String,
}

#[derive(Clone, Debug, Default)]
pub struct MissionInfo {
    pub source: String,
    pub found: bool,
    pub params: Vec<Param>,
    pub groups: Vec<Group>,
    pub warnings: Vec<String>,
}

// ───────────── препроцессор ─────────────

pub fn decode(bytes: &[u8]) -> String {
    let b = bytes.strip_prefix(&[0xEF, 0xBB, 0xBF]).unwrap_or(bytes);
    String::from_utf8_lossy(b).to_string()
}

/// Убирает // и /* */ вне строк; переводы строк сохраняются.
pub fn strip_comments(text: &str) -> String {
    let c: Vec<char> = text.chars().collect();
    let mut out = String::with_capacity(text.len());
    let mut i = 0;
    let mut in_str = false;
    while i < c.len() {
        let ch = c[i];
        if in_str {
            out.push(ch);
            if ch == '"' {
                if c.get(i + 1) == Some(&'"') {
                    out.push('"');
                    i += 1;
                } else {
                    in_str = false;
                }
            } else if ch == '\n' {
                in_str = false; // незакрытая строка не съедает остаток файла
            }
            i += 1;
        } else if ch == '"' {
            in_str = true;
            out.push(ch);
            i += 1;
        } else if ch == '/' && c.get(i + 1) == Some(&'/') {
            while i < c.len() && c[i] != '\n' {
                i += 1;
            }
        } else if ch == '/' && c.get(i + 1) == Some(&'*') {
            i += 2;
            while i < c.len() && !(c[i] == '*' && c.get(i + 1) == Some(&'/')) {
                if c[i] == '\n' {
                    out.push('\n');
                }
                i += 1;
            }
            i = (i + 2).min(c.len());
            out.push(' ');
        } else {
            out.push(ch);
            i += 1;
        }
    }
    out
}

/// Путь включаемого файла относительно папки включающего. None — путь вне миссии (начинается с «\» или уходит выше корня).
fn resolve(from: &str, inc: &str) -> Option<String> {
    let inc = inc.replace('/', "\\");
    if inc.starts_with('\\') || inc.contains(':') {
        return None;
    }
    let mut parts: Vec<&str> = from.split('\\').filter(|s| !s.is_empty()).collect();
    parts.pop();
    for p in inc.split('\\').filter(|s| !s.is_empty() && *s != ".") {
        if p == ".." {
            parts.pop()?;
        } else {
            parts.push(p);
        }
    }
    Some(parts.join("\\"))
}

const MAX_INCLUDE_DEPTH: usize = 8;

fn preprocess(src: &dyn Source, path: &str, depth: usize, out: &mut String, defs: &mut Vec<(String, String)>, warn: &mut Vec<String>) {
    let Some(bytes) = src.read(path) else {
        warn.push(format!("файл {} не найден в миссии", path));
        return;
    };
    let text = strip_comments(&decode(&bytes));
    let mut lines = text.lines();
    while let Some(line) = lines.next() {
        let t = line.trim_start();
        let Some(rest) = t.strip_prefix('#') else {
            out.push_str(line);
            out.push('\n');
            continue;
        };
        let mut full = rest.trim().to_string();
        while full.ends_with('\\') {
            full.pop();
            match lines.next() {
                Some(n) => {
                    full.push(' ');
                    full.push_str(n.trim());
                }
                None => break,
            }
        }
        let (word, arg) = match full.find(char::is_whitespace) {
            Some(i) => (&full[..i], full[i..].trim()),
            None => (full.as_str(), ""),
        };
        match word {
            "include" => {
                let name = arg.trim_matches(|c| c == '"' || c == '<' || c == '>' || c == '\'').trim();
                if depth >= MAX_INCLUDE_DEPTH {
                    warn.push(format!("#include \"{}\": слишком глубокая вложенность, пропущен", name));
                } else {
                    match resolve(&path.replace('/', "\\"), name) {
                        Some(p) => preprocess(src, &p, depth + 1, out, defs, warn),
                        None => warn.push(format!("#include \"{}\" — файл вне миссии (из игры или мода), пропущен", name)),
                    }
                }
            }
            "define" => {
                let id_end = arg.find(|c: char| !(c.is_ascii_alphanumeric() || c == '_')).unwrap_or(arg.len());
                let (name, value) = (&arg[..id_end], &arg[id_end..]);
                // Только простые макросы-значения; макросы с аргументами не раскрываются.
                if !name.is_empty() && !value.starts_with('(') {
                    defs.push((name.to_string(), value.trim().to_string()));
                }
            }
            _ => {}
        }
        out.push('\n');
    }
}

// ───────────── разбор классов ─────────────

#[derive(Clone, Debug, PartialEq)]
pub enum Val {
    Str(String),
    Raw(String),
    Arr(Vec<Val>),
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Class {
    pub name: String,
    pub parent: String,
    pub props: Vec<(String, Val)>,
    pub classes: Vec<Class>,
}

struct Parser {
    c: Vec<char>,
    i: usize,
}

fn is_ident(ch: char) -> bool {
    ch.is_alphanumeric() || ch == '_'
}

impl Parser {
    fn peek(&self) -> Option<char> {
        self.c.get(self.i).copied()
    }
    fn ws(&mut self) {
        while self.peek().map(|c| c.is_whitespace()).unwrap_or(false) {
            self.i += 1;
        }
    }
    fn ident(&mut self) -> String {
        let s = self.i;
        while self.peek().map(is_ident).unwrap_or(false) {
            self.i += 1;
        }
        self.c[s..self.i].iter().collect()
    }
    /// До «;» включительно; «}» не съедается.
    fn skip_statement(&mut self) {
        while let Some(ch) = self.peek() {
            if ch == '}' {
                return;
            }
            self.i += 1;
            if ch == ';' {
                return;
            }
            if ch == '"' {
                self.i -= 1;
                self.string();
            }
        }
    }
    /// Строка в кавычках; «""» внутри — кавычка. Незакрытая строка кончается в конце строки файла.
    fn string(&mut self) -> String {
        let mut s = String::new();
        self.i += 1;
        while let Some(ch) = self.peek() {
            if ch == '\n' {
                break;
            }
            self.i += 1;
            if ch == '"' {
                if self.peek() == Some('"') {
                    s.push('"');
                    self.i += 1;
                } else {
                    break;
                }
            } else {
                s.push(ch);
            }
        }
        s
    }
    fn raw_until(&mut self, stops: &[char]) -> String {
        let s = self.i;
        while let Some(ch) = self.peek() {
            if stops.contains(&ch) {
                break;
            }
            self.i += 1;
        }
        self.c[s..self.i].iter().collect::<String>().trim().to_string()
    }
    fn scalar(&mut self) -> Val {
        if self.peek() == Some('"') {
            let s = self.string();
            self.raw_until(&[';', '}', '\n']);
            Val::Str(s)
        } else {
            Val::Raw(self.raw_until(&[';', '}', '\n']))
        }
    }
    fn array(&mut self, depth: usize) -> Val {
        let mut v = Vec::new();
        self.i += 1; // {
        loop {
            self.ws();
            match self.peek() {
                None => break,
                Some('}') => {
                    self.i += 1;
                    break;
                }
                Some(',') | Some(';') => self.i += 1,
                Some('{') if depth < 16 => v.push(self.array(depth + 1)),
                Some('"') => {
                    let s = self.string();
                    self.raw_until(&[',', '}', ';']);
                    v.push(Val::Str(s));
                }
                Some(_) => {
                    let before = self.i;
                    let r = self.raw_until(&[',', '}', ';']);
                    if self.i == before {
                        self.i += 1;
                    } else {
                        v.push(Val::Raw(r));
                    }
                }
            }
        }
        Val::Arr(v)
    }
    fn body(&mut self, top: bool, depth: usize) -> Class {
        let mut cls = Class::default();
        loop {
            self.ws();
            let Some(ch) = self.peek() else { break };
            if ch == '}' {
                if top {
                    self.i += 1; // лишняя скобка в «грязном» файле
                    continue;
                }
                break;
            }
            if !is_ident(ch) {
                self.i += 1;
                continue;
            }
            let word = self.ident();
            self.ws();
            if word.eq_ignore_ascii_case("class") {
                let name = self.ident();
                self.ws();
                let mut parent = String::new();
                if self.peek() == Some(':') {
                    self.i += 1;
                    self.ws();
                    parent = self.ident();
                    self.ws();
                }
                if self.peek() == Some('{') && depth < 32 {
                    self.i += 1;
                    let mut c = self.body(false, depth + 1);
                    c.name = name;
                    c.parent = parent;
                    if self.peek() == Some('}') {
                        self.i += 1;
                    }
                    cls.classes.push(c);
                }
                continue;
            }
            if word.eq_ignore_ascii_case("delete") {
                self.skip_statement();
                continue;
            }
            let mut is_arr = false;
            if self.peek() == Some('[') {
                self.raw_until(&[']', ';', '\n']);
                if self.peek() == Some(']') {
                    self.i += 1;
                }
                is_arr = true;
                self.ws();
            }
            if self.peek() == Some('+') {
                self.i += 1;
            }
            if self.peek() != Some('=') {
                self.skip_statement();
                continue;
            }
            self.i += 1;
            self.ws();
            let v = if self.peek() == Some('{') { self.array(0) } else { self.scalar() };
            // name[] = значение без скобок — считаем массивом из одного элемента.
            let v = match v {
                Val::Arr(a) => Val::Arr(a),
                other if is_arr => Val::Arr(vec![other]),
                other => other,
            };
            cls.props.push((word, v));
        }
        cls
    }
}

pub fn parse_classes(text: &str) -> Class {
    Parser { c: text.chars().collect(), i: 0 }.body(true, 0)
}

fn prop<'a>(c: &'a Class, siblings: &'a [Class], name: &str, depth: usize) -> Option<&'a Val> {
    if let Some((_, v)) = c.props.iter().rev().find(|(k, _)| k.eq_ignore_ascii_case(name)) {
        return Some(v);
    }
    if c.parent.is_empty() || depth > 8 {
        return None;
    }
    let p = siblings.iter().find(|s| s.name.eq_ignore_ascii_case(&c.parent))?;
    prop(p, siblings, name, depth + 1)
}

fn expand<'a>(s: &'a str, defs: &'a [(String, String)]) -> &'a str {
    let mut cur = s.trim();
    for _ in 0..6 {
        match defs.iter().rev().find(|(k, _)| k == cur) {
            Some((_, v)) => cur = v.trim(),
            None => break,
        }
    }
    cur
}

/// Числовое значение параметра: как записано, без «+» и скобок; None — не число.
fn number(v: &Val, defs: &[(String, String)]) -> Option<String> {
    let s = match v {
        Val::Raw(s) | Val::Str(s) => expand(s, defs),
        Val::Arr(_) => return None,
    };
    let s = s.trim().trim_start_matches('(').trim_end_matches(')').trim().trim_start_matches('+');
    let f: f64 = s.parse().ok()?;
    f.is_finite().then(|| s.to_string())
}

fn text(v: &Val, defs: &[(String, String)], strings: &dyn Fn(&str) -> Option<String>) -> String {
    let s = match v {
        Val::Str(s) => s.clone(),
        Val::Raw(s) => {
            let e = expand(s, defs);
            e.trim_matches('"').to_string()
        }
        Val::Arr(_) => String::new(),
    };
    if let Some(key) = s.strip_prefix('$') {
        return strings(key).unwrap_or(s);
    }
    s
}

pub fn same_number(a: &str, b: &str) -> bool {
    match (a.trim().parse::<f64>(), b.trim().parse::<f64>()) {
        (Ok(x), Ok(y)) => (x - y).abs() < 1e-9,
        _ => a.trim() == b.trim(),
    }
}

/// Разбирает class Params из уже склеенного текста (комментарии сняты, include раскрыты).
pub fn parse_params(text_in: &str, defs: &[(String, String)], strings: &dyn Fn(&str) -> Option<String>, warn: &mut Vec<String>) -> Vec<Param> {
    let root = parse_classes(text_in);
    let mut out: Vec<Param> = Vec::new();
    // Блоков Params может быть несколько (основной файл + include): параметры складываются, поздний с тем же именем заменяет ранний.
    for params in root.classes.iter().filter(|c| c.name.eq_ignore_ascii_case("Params")) {
        for c in &params.classes {
            if c.name.is_empty() {
                continue;
            }
            let Some(Val::Arr(vals)) = prop(c, &params.classes, "values", 0) else {
                warn.push(format!("параметр {}: нет values[] — пропущен", c.name));
                continue;
            };
            let values: Vec<String> = vals.iter().filter_map(|v| number(v, defs)).collect();
            if values.is_empty() || values.len() != vals.len() {
                warn.push(format!("параметр {}: values[] должен состоять из чисел — пропущен", c.name));
                continue;
            }
            let mut texts: Vec<String> = match prop(c, &params.classes, "texts", 0) {
                Some(Val::Arr(t)) => t.iter().map(|v| text(v, defs, strings)).collect(),
                _ => Vec::new(),
            };
            if !texts.is_empty() && texts.len() != values.len() {
                warn.push(format!("параметр {}: texts[] ({}) и values[] ({}) разной длины", c.name, texts.len(), values.len()));
            }
            texts.truncate(values.len());
            for i in texts.len()..values.len() {
                texts.push(values[i].clone());
            }
            for (i, t) in texts.iter_mut().enumerate() {
                if t.trim().is_empty() {
                    *t = values[i].clone();
                }
            }
            let title = prop(c, &params.classes, "title", 0).map(|v| text(v, defs, strings)).filter(|t| !t.trim().is_empty()).unwrap_or_else(|| c.name.clone());
            let default = prop(c, &params.classes, "default", 0).and_then(|v| number(v, defs)).unwrap_or_else(|| values[0].clone());
            let default_index = values.iter().position(|v| same_number(v, &default));
            let p = Param { name: c.name.clone(), title: title.trim().to_string(), values, texts, default, default_index };
            match out.iter_mut().find(|o| o.name.eq_ignore_ascii_case(&p.name)) {
                Some(o) => *o = p,
                None => out.push(p),
            }
        }
    }
    out
}

/// Текст из stringtable.xml по ключу (без «$»): Russian, затем Original, затем English.
pub fn stringtable_lookup(xml: &str, key: &str) -> Option<String> {
    // ASCII-регистр: смещения в lower и xml совпадают побайтно.
    let lower = xml.to_ascii_lowercase();
    let needle = format!("id=\"{}\"", key.to_ascii_lowercase());
    let at = lower.find(&needle)?;
    let end = lower[at..].find("</key>").map(|e| at + e).unwrap_or(xml.len());
    let block = &xml[at..end];
    let block_l = &lower[at..end];
    for tag in ["russian", "original", "english"] {
        let open = format!("<{}>", tag);
        if let Some(s) = block_l.find(&open) {
            let from = s + open.len();
            if let Some(e) = block_l[from..].find("</") {
                let t = &block[from..from + e];
                return Some(t.replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"").replace("&apos;", "'").replace("&amp;", "&").trim().to_string());
            }
        }
    }
    None
}

pub fn parse_groups(json: &str) -> Result<Vec<Group>, String> {
    let v: serde_json::Value = serde_json::from_str(json.trim_start_matches('\u{feff}')).map_err(|e| e.to_string())?;
    // Массив групп или объект {"groups": [...]}.
    let arr = match &v {
        serde_json::Value::Object(o) => o.get("groups").cloned().unwrap_or(serde_json::Value::Null),
        other => other.clone(),
    };
    let groups: Vec<Group> = serde_json::from_value(arr).map_err(|e| e.to_string())?;
    Ok(groups.into_iter().filter(|g| !g.group.trim().is_empty() || !g.params.is_empty()).collect())
}

pub const SCENARIO_JSON: &str = "a3opt_scenario.json";

pub fn load(src: &dyn Source, label: &str) -> MissionInfo {
    let mut info = MissionInfo { source: label.to_string(), ..Default::default() };
    if src.read("description.ext").is_none() {
        info.warnings.push("в миссии нет description.ext — параметров нет".into());
        return info;
    }
    info.found = true;
    let mut text_all = String::new();
    let mut defs = Vec::new();
    preprocess(src, "description.ext", 0, &mut text_all, &mut defs, &mut info.warnings);
    let table = src.read("stringtable.xml").map(|b| decode(&b));
    let strings = |key: &str| table.as_ref().and_then(|t| stringtable_lookup(t, key));
    info.params = parse_params(&text_all, &defs, &strings, &mut info.warnings);
    if let Some(b) = src.read(SCENARIO_JSON) {
        match parse_groups(&decode(&b)) {
            Ok(g) => info.groups = g,
            Err(e) => info.warnings.push(format!("{}: не разобран ({})", SCENARIO_JSON, e)),
        }
    }
    info
}

/// Миссия по имени шаблона: MPMissions\<шаблон>.pbo или папка MPMissions\<шаблон>.
pub fn load_template(game: &Path, template: &str) -> MissionInfo {
    let dir = game.join("MPMissions");
    let pbo = dir.join(format!("{}.pbo", template));
    if pbo.is_file() {
        return match Pbo::open(&pbo) {
            Ok(p) => load(&p, &format!("PBO {}", pbo.display())),
            Err(e) => MissionInfo { source: pbo.display().to_string(), warnings: vec![format!("PBO не читается: {}", e)], ..Default::default() },
        };
    }
    let folder = dir.join(template);
    if folder.is_dir() {
        return load(&DirSource(folder.clone()), &format!("папка {}", folder.display()));
    }
    MissionInfo { source: template.to_string(), warnings: vec!["миссии нет в MPMissions (шаблон из мода или server.cfg) — параметры недоступны".into()], ..Default::default() }
}

/// Параметры по группам: (название, примечание, номера параметров). Без a3opt_scenario.json — одна группа без названия.
pub fn grouped(info: &MissionInfo) -> Vec<(String, String, Vec<usize>)> {
    let mut used = vec![false; info.params.len()];
    let mut out = Vec::new();
    for g in &info.groups {
        let mut idx = Vec::new();
        for name in &g.params {
            if let Some(i) = info.params.iter().position(|p| p.name.eq_ignore_ascii_case(name.trim())) {
                if !used[i] {
                    used[i] = true;
                    idx.push(i);
                }
            }
        }
        if !idx.is_empty() {
            out.push((g.group.trim().to_string(), g.note.trim().to_string(), idx));
        }
    }
    let rest: Vec<usize> = (0..info.params.len()).filter(|i| !used[*i]).collect();
    if !rest.is_empty() {
        out.push((if out.is_empty() { String::new() } else { "Прочее".to_string() }, String::new(), rest));
    }
    out
}

/// Номер выбранного значения: сохранённое, если оно есть среди values, иначе значение миссии по умолчанию.
pub fn selected_index(p: &Param, saved: Option<&BTreeMap<String, String>>) -> Option<usize> {
    saved
        .and_then(|m| m.iter().find(|(k, _)| k.eq_ignore_ascii_case(&p.name)))
        .and_then(|(_, v)| p.values.iter().position(|x| same_number(x, v)))
        .or(p.default_index)
}

/// Что писать в class Params сервера: (имя, значение) для каждого параметра миссии.
pub fn resolved(info: &MissionInfo, saved: Option<&BTreeMap<String, String>>) -> Vec<(String, String)> {
    info.params
        .iter()
        .map(|p| (p.name.clone(), selected_index(p, saved).map(|i| p.values[i].clone()).unwrap_or_else(|| p.default.clone())))
        .collect()
}

/// Значения другой миссии, подходящие этой: совпало имя параметра и значение есть в values.
pub fn copy_matching(dst: &MissionInfo, src_saved: &BTreeMap<String, String>) -> BTreeMap<String, String> {
    let mut out = BTreeMap::new();
    for p in &dst.params {
        if let Some((_, v)) = src_saved.iter().find(|(k, _)| k.eq_ignore_ascii_case(&p.name)) {
            if let Some(i) = p.values.iter().position(|x| same_number(x, v)) {
                out.insert(p.name.clone(), p.values[i].clone());
            }
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    fn parse(text_in: &str) -> (Vec<Param>, Vec<String>) {
        let mut w = Vec::new();
        let p = parse_params(&strip_comments(text_in), &[], &|_| None, &mut w);
        (p, w)
    }

    #[test]
    fn plain_params_block() {
        let (p, w) = parse(
            r#"author = "A3MCP";
class Params
{
    class NF_start
    {
        title = "Начало игры";
        values[] = {0, 1, 2};
        texts[] = {"Хост выбирает в игре", "Холодный обломок", "Подвал"};
        default = 0;
    };
    class NF_zeus
    {
        title = "Зевс у игроков";
        values[] = {0, 1, 2};
        texts[] = {"Нет", "С первой минуты", "Выключен"};
        default = 1;
    };
};
class Header { gameType = Coop; minPlayers = 1; };
"#,
        );
        assert!(w.is_empty(), "{:?}", w);
        assert_eq!(p.len(), 2);
        assert_eq!(p[0].name, "NF_start");
        assert_eq!(p[0].title, "Начало игры");
        assert_eq!(p[0].values, vec!["0", "1", "2"]);
        assert_eq!(p[0].texts[1], "Холодный обломок");
        assert_eq!(p[0].default_index, Some(0));
        assert_eq!((p[1].default.as_str(), p[1].default_index), ("1", Some(1)));
    }

    #[test]
    fn dirty_input_comments_order_spacing_no_texts() {
        let (p, w) = parse(
            r#"// class Params { class Fake { values[]={1}; }; };
/* class Params
   { class Fake2 { values[] = {1}; }; }; */
onLoadName = "Имя с // не комментарием и скобкой { внутри";
CLASS   params{
  class  One{default=30;texts [] = {"полчаса; да","час ""пик""",};values[]={ 30 ,60 , };title="Время, мин";};
	class Two : One { title = Без кавычек; default = 999; }
  class Three { title = "Дробные"; values[] = {0.25, -1, +2, 1e2}; }
  class Broken { title = "Нет значений"; default = 1; };
  class Words { title = "Не числа"; values[] = {low, high}; };
  class Code { title = "x"; values[] = {0,1}; texts[] = {"a"}; default = 1; function = "fn_x"; isGlobal = 1; };
  мусор ??? ;
  class Last { values[]={7}; }
};
}
respawn = 3;
"#,
        );
        let names: Vec<&str> = p.iter().map(|x| x.name.as_str()).collect();
        assert_eq!(names, vec!["One", "Two", "Three", "Code", "Last"], "{:?}", w);
        assert_eq!(p[0].title, "Время, мин");
        assert_eq!(p[0].values, vec!["30", "60"]);
        assert_eq!(p[0].texts, vec!["полчаса; да", "час \"пик\""]);
        assert_eq!(p[0].default_index, Some(0));
        // Наследование: values/texts от One, свой заголовок; default не из списка.
        assert_eq!(p[1].title, "Без кавычек");
        assert_eq!(p[1].values, vec!["30", "60"]);
        assert_eq!((p[1].default.as_str(), p[1].default_index), ("999", None));
        // Нет texts → показываются сами значения; нет default → первое значение.
        assert_eq!(p[2].values, vec!["0.25", "-1", "2", "1e2"]);
        assert_eq!(p[2].texts, vec!["0.25", "-1", "2", "1e2"]);
        assert_eq!(p[2].default_index, Some(0));
        // texts короче values → дополняется значениями.
        assert_eq!(p[3].texts, vec!["a", "1"]);
        assert_eq!(p[4].title, "Last");
        assert!(w.iter().any(|m| m.contains("Broken")), "{:?}", w);
        assert!(w.iter().any(|m| m.contains("Words")), "{:?}", w);
        assert!(!names.contains(&"Fake") && !names.contains(&"Fake2"));
    }

    #[test]
    fn no_params_and_garbage_do_not_panic() {
        assert!(parse("").0.is_empty());
        assert!(parse("author = \"x\";\nclass Header { gameType = Coop; };").0.is_empty());
        assert!(parse("class Params").0.is_empty());
        assert!(parse("class Params {").0.is_empty());
        assert!(parse("class Params { class A { values[] = {1, 2").0.len() <= 1);
        assert!(parse("}}}};;;{{{ class Params { class A { values[] = {{1,2},{3}}; }; };").0.is_empty());
        assert!(parse("class Params { class A { title = \"не закрыта; values[] = {1};\n default = 1; }; };").0.is_empty());
        let deep = "class A {".repeat(200);
        let _ = parse(&deep);
        let arr = format!("class Params {{ class A {{ values[] = {}1{}; }}; }};", "{".repeat(100), "}".repeat(100));
        let _ = parse(&arr);
    }

    fn mission_files() -> Vec<(String, Vec<u8>)> {
        vec![
            (
                "description.ext".to_string(),
                "\u{feff}#include \"cfg\\includes.hpp\"\r\n#include \"\\a3\\functions_f\\Params\\paramWeather.hpp\"\r\n#define DAY 12\r\n#define NIGHT_TEXT \"Ночь\"\r\n#define FN(x) x\r\nauthor = \"t\";\r\nclass Params\r\n{\r\n    #include \"cfg\\time.hpp\"\r\n    class Local { title = $STR_local; values[] = {0,1}; default = 1; };\r\n};\r\n"
                    .as_bytes()
                    .to_vec(),
            ),
            ("cfg\\includes.hpp".to_string(), b"#include \"params\\extra.hpp\"\n#include \"missing.hpp\"\n".to_vec()),
            ("cfg\\params\\extra.hpp".to_string(), "class Params { class FromInclude { title = \"Из include\"; values[] = {1,2,3}; default = 2; }; };\n".as_bytes().to_vec()),
            ("cfg\\time.hpp".to_string(), "class Hour { title = \"Час\"; values[] = {0, DAY}; texts[] = {NIGHT_TEXT, \"День\"}; default = DAY; }; // из ..\\cfg\n#include \"..\\cfg\\loop.hpp\"\n".as_bytes().to_vec()),
            ("cfg\\loop.hpp".to_string(), b"#include \"loop.hpp\"\n".to_vec()),
            (
                "stringtable.xml".to_string(),
                "<Project><Package><Key ID=\"STR_other\"><Original>Other</Original></Key><Key ID=\"STR_local\"><Original>Local &amp; co</Original><Russian>Местный &amp; ко</Russian></Key></Package></Project>".as_bytes().to_vec(),
            ),
            (
                SCENARIO_JSON.to_string(),
                "[{\"group\":\"Время и погода\",\"params\":[\"hour\",\"NoSuch\"],\"note\":\"Влияет на видимость\"},{\"group\":\"Пустая\",\"params\":[\"NoSuch\"]},{\"group\":\"Силы\",\"params\":[\"FromInclude\",\"Hour\"]}]".as_bytes().to_vec(),
            ),
        ]
    }

    fn check_mission(info: &MissionInfo) {
        assert!(info.found);
        let names: Vec<&str> = info.params.iter().map(|x| x.name.as_str()).collect();
        assert_eq!(names, vec!["FromInclude", "Hour", "Local"], "{:?}", info.warnings);
        let hour = &info.params[1];
        assert_eq!(hour.values, vec!["0", "12"], "макрос DAY раскрыт");
        assert_eq!(hour.texts, vec!["Ночь", "День"]);
        assert_eq!(hour.default_index, Some(1));
        assert_eq!(info.params[2].title, "Местный & ко", "заголовок из stringtable.xml");
        assert!(info.warnings.iter().any(|w| w.contains("missing.hpp")), "{:?}", info.warnings);
        assert!(info.warnings.iter().any(|w| w.contains("paramWeather.hpp") && w.contains("вне миссии")), "{:?}", info.warnings);
        assert!(info.warnings.iter().any(|w| w.contains("вложенность")), "зацикленный include обрывается: {:?}", info.warnings);
        // Группы: неизвестные имена пропущены, пустая группа не показывается, параметр входит только в первую группу.
        let g = grouped(info);
        assert_eq!(g.len(), 3);
        assert_eq!((g[0].0.as_str(), g[0].1.as_str(), g[0].2.clone()), ("Время и погода", "Влияет на видимость", vec![1]));
        assert_eq!((g[1].0.as_str(), g[1].2.clone()), ("Силы", vec![0]));
        assert_eq!((g[2].0.as_str(), g[2].2.clone()), ("Прочее", vec![2]));
    }

    #[test]
    fn includes_defines_stringtable_and_groups_from_memory() {
        check_mission(&load(&MemSource(mission_files()), "память"));
    }

    #[test]
    fn same_mission_read_from_a_pbo_plain_and_compressed() {
        let files = mission_files();
        for packed in [false, true] {
            let list: Vec<(&str, &[u8], bool)> = files.iter().map(|(n, d)| (n.as_str(), d.as_slice(), packed)).collect();
            let pbo = Pbo::parse(crate::pbo_read::sample_pbo(None, &list)).unwrap();
            check_mission(&load(&pbo, "pbo"));
        }
    }

    #[test]
    fn mission_without_description_or_json() {
        let info = load(&MemSource(vec![("mission.sqm".into(), b"x".to_vec())]), "x");
        assert!(!info.found && info.params.is_empty() && !info.warnings.is_empty());
        let info = load(&MemSource(vec![("description.ext".into(), b"class Params { class A { values[] = {1,2}; }; };".to_vec()), (SCENARIO_JSON.into(), b"{ not json".to_vec())]), "x");
        assert_eq!(info.params.len(), 1);
        assert!(info.groups.is_empty());
        assert!(info.warnings.iter().any(|w| w.contains(SCENARIO_JSON)));
        assert_eq!(grouped(&info), vec![(String::new(), String::new(), vec![0])]);
        // Объект-обёртка {"groups": [...]} тоже принимается.
        assert_eq!(parse_groups("{\"groups\":[{\"group\":\"G\",\"params\":[\"A\"]}]}").unwrap()[0].group, "G");
    }

    #[test]
    fn saved_values_defaults_and_copy_between_missions() {
        let a = load(&MemSource(vec![("description.ext".into(), b"class Params { class T { values[] = {1,2,4}; default = 2; }; class W { values[] = {0,1}; default = 0; }; class OnlyA { values[] = {5}; }; };".to_vec())]), "a");
        let b = load(&MemSource(vec![("description.ext".into(), b"class Params { class t { values[] = {1,2}; default = 1; }; class W { values[] = {0,1}; default = 1; }; class OnlyB { values[] = {9,8}; default = 8; }; };".to_vec())]), "b");
        let mut saved_a = BTreeMap::new();
        saved_a.insert("T".to_string(), "4".to_string());
        saved_a.insert("W".to_string(), "1.0".to_string());
        saved_a.insert("Gone".to_string(), "3".to_string());
        assert_eq!(resolved(&a, Some(&saved_a)), vec![("T".into(), "4".into()), ("W".into(), "1".into()), ("OnlyA".into(), "5".into())]);
        assert_eq!(resolved(&a, None), vec![("T".into(), "2".into()), ("W".into(), "0".into()), ("OnlyA".into(), "5".into())]);
        // Значение 4 в миссии b не предусмотрено — не копируется; W совпал по имени и значению.
        let copied = copy_matching(&b, &saved_a);
        assert_eq!(copied.len(), 1);
        assert_eq!(copied.get("W").map(String::as_str), Some("1"));
        assert_eq!(resolved(&b, Some(&copied)), vec![("t".into(), "1".into()), ("W".into(), "1".into()), ("OnlyB".into(), "8".into())]);
        // Сохранённое значение, которого больше нет в миссии, заменяется умолчанием миссии.
        let mut stale = BTreeMap::new();
        stale.insert("T".to_string(), "77".to_string());
        assert_eq!(resolved(&a, Some(&stale))[0].1, "2");
    }
}
