// Читатель PBO (только чтение): заголовок, несжатые записи и сжатые LZSS (метод Cprs).
// Формат — как в Arma3_MCP\arma_mcp\pbo.py: запись заголовка = имя\0 + 5 × u32 (метод, исходный размер,
// резерв, время, размер в файле); первая запись с пустым именем и методом Vers несёт свойства (prefix …);
// пустая запись без Vers завершает заголовок, дальше данные записей подряд.
use std::path::Path;

pub const VERS: u32 = 0x5665_7273;
pub const CPRS: u32 = 0x4370_7273;

#[derive(Clone, Debug, PartialEq)]
pub struct Entry {
    pub name: String,
    pub method: u32,
    pub orig: u32,
    pub ts: u32,
    pub size: u32,
    pub offset: usize,
}

#[derive(Debug)]
pub struct Pbo {
    pub props: Vec<(String, String)>,
    pub entries: Vec<Entry>,
    data: Vec<u8>,
}

fn cstr(b: &[u8], i: &mut usize) -> Result<String, String> {
    let s = *i;
    while *i < b.len() && b[*i] != 0 {
        *i += 1;
    }
    if *i >= b.len() {
        return Err("обрыв заголовка PBO".into());
    }
    let r = String::from_utf8_lossy(&b[s..*i]).to_string();
    *i += 1;
    Ok(r)
}

fn u32le(b: &[u8], i: usize) -> u32 {
    u32::from_le_bytes([b[i], b[i + 1], b[i + 2], b[i + 3]])
}

/// Имя записи для сравнения: обратные слэши, без ведущего слэша, нижний регистр.
pub fn norm(name: &str) -> String {
    name.replace('/', "\\").trim_start_matches('\\').to_lowercase()
}

impl Pbo {
    pub fn parse(data: Vec<u8>) -> Result<Pbo, String> {
        let mut i = 0usize;
        let mut props = Vec::new();
        let mut entries: Vec<Entry> = Vec::new();
        loop {
            let name = cstr(&data, &mut i)?;
            if i + 20 > data.len() {
                return Err("обрыв заголовка PBO".into());
            }
            let (method, orig, ts, size) = (u32le(&data, i), u32le(&data, i + 4), u32le(&data, i + 12), u32le(&data, i + 16));
            i += 20;
            if name.is_empty() {
                if method == VERS {
                    loop {
                        let k = cstr(&data, &mut i)?;
                        if k.is_empty() {
                            break;
                        }
                        let v = cstr(&data, &mut i)?;
                        props.push((k, v));
                    }
                    continue;
                }
                break;
            }
            if entries.len() >= 200_000 {
                return Err("слишком много записей в заголовке PBO".into());
            }
            entries.push(Entry { name, method, orig, ts, size, offset: 0 });
        }
        let mut off = i;
        for e in entries.iter_mut() {
            e.offset = off;
            off = off.checked_add(e.size as usize).ok_or("переполнение размера записи PBO")?;
        }
        if off > data.len() {
            return Err("PBO обрезан: данные записей выходят за конец файла".into());
        }
        Ok(Pbo { props, entries, data })
    }

    pub fn open(path: &Path) -> Result<Pbo, String> {
        Pbo::parse(std::fs::read(path).map_err(|e| format!("{}: {}", path.display(), e))?)
    }

    pub fn find(&self, name: &str) -> Option<&Entry> {
        let n = norm(name);
        self.entries.iter().find(|e| norm(&e.name) == n)
    }

    pub fn read(&self, e: &Entry) -> Result<Vec<u8>, String> {
        let raw = self.data.get(e.offset..e.offset + e.size as usize).ok_or_else(|| format!("{}: запись за концом файла", e.name))?;
        match e.method {
            0 => Ok(raw.to_vec()),
            CPRS => lzss_decompress(raw, e.orig as usize).map_err(|m| format!("{}: {}", e.name, m)),
            m => Err(format!("{}: неизвестный способ упаковки {:#x}", e.name, m)),
        }
    }

    /// None — файла нет в PBO; Some(Err) — есть, но не читается.
    pub fn read_file(&self, name: &str) -> Option<Result<Vec<u8>, String>> {
        self.find(name).map(|e| self.read(e))
    }

    pub fn prefix(&self) -> Option<&str> {
        self.props.iter().find(|(k, _)| k.eq_ignore_ascii_case("prefix")).map(|(_, v)| v.as_str())
    }
}

/// LZSS от BI (Cprs): байт флагов на 8 элементов; бит 1 — литерал, бит 0 — ссылка из двух байт
/// (смещение назад 12 бит, длина 4 бита + 3). Ссылка до начала данных даёт пробелы.
/// После данных — 4 байта суммы байтов результата (u32).
pub fn lzss_decompress(data: &[u8], out_size: usize) -> Result<Vec<u8>, String> {
    const CUT: &str = "обрыв сжатых данных (Cprs)";
    let mut out: Vec<u8> = Vec::with_capacity(out_size);
    let n = data.len();
    let mut i = 0usize;
    while out.len() < out_size {
        if i >= n {
            return Err(CUT.into());
        }
        let flags = data[i];
        i += 1;
        for bit in 0..8 {
            if out.len() >= out_size {
                break;
            }
            if flags & (1 << bit) != 0 {
                if i >= n {
                    return Err(CUT.into());
                }
                out.push(data[i]);
                i += 1;
                continue;
            }
            if i + 1 >= n {
                return Err(CUT.into());
            }
            let (b1, b2) = (data[i] as usize, data[i + 1] as usize);
            i += 2;
            let rpos = b1 | ((b2 & 0xF0) << 4);
            let mut rlen = ((b2 & 0x0F) + 3).min(out_size - out.len());
            let mut start = out.len() as isize - rpos as isize;
            if start + rlen as isize <= 0 {
                out.extend(std::iter::repeat(b' ').take(rlen));
                continue;
            }
            while start < 0 {
                out.push(b' ');
                start += 1;
                rlen -= 1;
            }
            let start = start as usize;
            if start >= out.len() {
                return Err("битые сжатые данные (Cprs): ссылка вперёд".into());
            }
            for k in 0..rlen {
                let c = out[start + k];
                out.push(c);
            }
        }
    }
    if i + 4 > n {
        return Err("нет контрольной суммы сжатой записи (Cprs)".into());
    }
    let sum = out.iter().fold(0u32, |a, b| a.wrapping_add(*b as u32));
    if u32le(data, i) != sum {
        return Err("неверная контрольная сумма сжатой записи (Cprs)".into());
    }
    Ok(out)
}

/// Упаковщик LZSS для образцов в тестах (жадный поиск совпадений в окне 4095 байт).
#[cfg(test)]
pub fn lzss_compress(src: &[u8]) -> Vec<u8> {
    let mut out = Vec::new();
    let mut i = 0usize;
    while i < src.len() {
        let flag_pos = out.len();
        out.push(0u8);
        let mut flags = 0u8;
        for bit in 0..8 {
            if i >= src.len() {
                break;
            }
            let mut best = (0usize, 0usize);
            for s in i.saturating_sub(4095)..i {
                let mut l = 0;
                while l < 18 && i + l < src.len() && src[s + l] == src[i + l] {
                    l += 1;
                }
                if l > best.0 {
                    best = (l, i - s);
                }
            }
            if best.0 >= 3 {
                let (l, d) = best;
                out.push((d & 0xFF) as u8);
                out.push((((d >> 4) & 0xF0) | (l - 3)) as u8);
                i += l;
            } else {
                flags |= 1 << bit;
                out.push(src[i]);
                i += 1;
            }
        }
        out[flag_pos] = flags;
    }
    let sum = src.iter().fold(0u32, |a, b| a.wrapping_add(*b as u32));
    out.extend_from_slice(&sum.to_le_bytes());
    out
}

/// Собирает PBO в памяти для тестов: (имя, данные, сжать?).
#[cfg(test)]
pub fn sample_pbo(prefix: Option<&str>, files: &[(&str, &[u8], bool)]) -> Vec<u8> {
    let mut out: Vec<u8> = vec![0];
    for v in [VERS, 0, 0, 0, 0] {
        out.extend_from_slice(&v.to_le_bytes());
    }
    if let Some(p) = prefix {
        out.extend_from_slice(b"prefix\0");
        out.extend_from_slice(p.as_bytes());
        out.push(0);
    }
    out.push(0);
    let blobs: Vec<Vec<u8>> = files.iter().map(|(_, d, packed)| if *packed { lzss_compress(d) } else { d.to_vec() }).collect();
    for ((name, data, packed), blob) in files.iter().zip(&blobs) {
        out.extend_from_slice(name.as_bytes());
        out.push(0);
        for v in [if *packed { CPRS } else { 0 }, data.len() as u32, 0, 0, blob.len() as u32] {
            out.extend_from_slice(&v.to_le_bytes());
        }
    }
    out.push(0);
    out.extend_from_slice(&[0u8; 20]);
    for b in &blobs {
        out.extend_from_slice(b);
    }
    let digest = sha1_smol::Sha1::from(&out).digest().bytes();
    out.push(0);
    out.extend_from_slice(&digest);
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    const TEXT: &str = "class Params\n{\n    class A { title = \"Альфа\"; values[] = {0, 1}; default = 0; };\n    class B { title = \"Бета\"; values[] = {0, 1}; default = 1; };\n    class C { title = \"Гамма\"; values[] = {0, 1}; default = 1; };\n};\n";

    #[test]
    fn reads_an_uncompressed_pbo_with_prefix_and_folders() {
        let bin: Vec<u8> = (0..=255u8).collect();
        let data = sample_pbo(Some("a3opt\\sample"), &[("description.ext", TEXT.as_bytes(), false), ("data\\blob.bin", &bin, false), ("empty.txt", b"", false)]);
        let p = Pbo::parse(data).unwrap();
        assert_eq!(p.prefix(), Some("a3opt\\sample"));
        assert_eq!(p.entries.iter().map(|e| e.name.as_str()).collect::<Vec<_>>(), vec!["description.ext", "data\\blob.bin", "empty.txt"]);
        assert_eq!(p.read_file("description.ext").unwrap().unwrap(), TEXT.as_bytes());
        // Имя ищется без учёта регистра и вида слэша.
        assert_eq!(p.read_file("DATA/Blob.BIN").unwrap().unwrap(), bin);
        assert_eq!(p.read_file("empty.txt").unwrap().unwrap(), b"");
        assert!(p.read_file("нет.txt").is_none());
    }

    #[test]
    fn reads_lzss_compressed_entries() {
        // Повторяющийся текст сжимается ссылками, в том числе перекрывающимися (длинная серия одного байта).
        let mut long = TEXT.repeat(40).into_bytes();
        long.extend(std::iter::repeat(b'x').take(500));
        long.extend_from_slice("конец".as_bytes());
        let packed = lzss_compress(&long);
        assert!(packed.len() < long.len() / 4, "образец должен реально сжиматься: {} из {}", packed.len(), long.len());
        assert_eq!(lzss_decompress(&packed, long.len()).unwrap(), long);

        let data = sample_pbo(None, &[("description.ext", &long, true), ("plain.txt", b"abc", false), ("tiny.txt", b"ab", true)]);
        let p = Pbo::parse(data).unwrap();
        assert_eq!(p.entries[0].method, CPRS);
        assert_eq!(p.entries[0].orig as usize, long.len());
        assert!((p.entries[0].size as usize) < long.len());
        assert_eq!(p.read_file("description.ext").unwrap().unwrap(), long);
        assert_eq!(p.read_file("plain.txt").unwrap().unwrap(), b"abc");
        assert_eq!(p.read_file("tiny.txt").unwrap().unwrap(), b"ab");
    }

    #[test]
    fn lzss_reference_before_the_start_gives_spaces() {
        // Флаги 0b0000_0010: элемент 0 — ссылка (смещение 5 при пустом выходе, длина 3) → три пробела;
        // элемент 1 — литерал 'A'.
        let mut data = vec![0b0000_0010u8, 5, 0, b'A'];
        let sum = 3 * 32 + b'A' as u32;
        data.extend_from_slice(&sum.to_le_bytes());
        assert_eq!(lzss_decompress(&data, 4).unwrap(), b"   A");
    }

    #[test]
    fn broken_input_is_an_error_not_a_panic() {
        let long = TEXT.repeat(10).into_bytes();
        let mut packed = lzss_compress(&long);
        let n = packed.len();
        packed[n - 1] ^= 0xFF;
        assert!(lzss_decompress(&packed, long.len()).unwrap_err().contains("контрольная сумма"));
        assert!(lzss_decompress(&packed[..n / 2], long.len()).is_err());
        assert!(lzss_decompress(&[0u8, 0, 0], 10).is_err(), "ссылка вперёд при нулевом смещении");
        assert!(Pbo::parse(vec![1, 2, 3]).is_err());
        assert!(Pbo::parse(Vec::new()).is_err());
        // Заголовок обещает больше данных, чем есть в файле.
        let mut cut = sample_pbo(None, &[("a.txt", b"0123456789", false)]);
        cut.truncate(cut.len() - 25);
        assert!(Pbo::parse(cut).is_err());
        // Неизвестный метод упаковки.
        let mut odd = sample_pbo(None, &[("a.txt", b"0123456789", false)]);
        let pos = odd.windows(6).position(|w| w == b"a.txt\0").unwrap() + 6;
        odd[pos..pos + 4].copy_from_slice(&0x1234u32.to_le_bytes());
        let p = Pbo::parse(odd).unwrap();
        assert!(p.read_file("a.txt").unwrap().is_err());
    }
}
