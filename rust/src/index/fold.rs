use unicode_normalization::UnicodeNormalization;

/// Folds text for accent/diacritic-insensitive, Turkish-aware search.
/// Example: `İSTİSNA`, `Istisna`, `istisna` all fold to `istisna`.
pub fn fold_text(input: &str) -> String {
    let mut out = String::with_capacity(input.len());
    for ch in input.chars() {
        let mapped: String = match ch {
            'İ' | 'I' | 'ı' | 'î' | 'Î' => "i".to_string(),
            'Ç' | 'ç' => "c".to_string(),
            'Ğ' | 'ğ' => "g".to_string(),
            'Ö' | 'ö' => "o".to_string(),
            'Ş' | 'ş' => "s".to_string(),
            'Ü' | 'ü' | 'û' | 'Û' => "u".to_string(),
            'Â' | 'â' => "a".to_string(),
            other => other.to_lowercase().to_string(),
        };
        // Decompose remaining accents and drop combining marks (é -> e).
        for decomposed in mapped.nfd() {
            if !is_combining_mark(decomposed) {
                out.push(decomposed);
            }
        }
    }
    out
}

fn is_combining_mark(ch: char) -> bool {
    matches!(ch as u32, 0x0300..=0x036F | 0x1AB0..=0x1AFF | 0x1DC0..=0x1DFF | 0x20D0..=0x20FF | 0xFE20..=0xFE2F)
}

/// Folds one character using the same rules as [fold_text].
pub fn fold_char(ch: char) -> String {
    let mapped: String = match ch {
        'İ' | 'I' | 'ı' | 'î' | 'Î' => "i".to_string(),
        'Ç' | 'ç' => "c".to_string(),
        'Ğ' | 'ğ' => "g".to_string(),
        'Ö' | 'ö' => "o".to_string(),
        'Ş' | 'ş' => "s".to_string(),
        'Ü' | 'ü' | 'û' | 'Û' => "u".to_string(),
        'Â' | 'â' => "a".to_string(),
        other => other.to_lowercase().to_string(),
    };
    let mut out = String::new();
    for decomposed in mapped.nfd() {
        if !is_combining_mark(decomposed) {
            out.push(decomposed);
        }
    }
    out
}

/// Returns `(folded_text, map)` where `map[i]` is the byte offset in the
/// original text of the character that produced folded byte `i`. `map` has
/// one extra trailing entry equal to `input.len()`.
pub fn fold_with_map(input: &str) -> (String, Vec<usize>) {
    let mut out = String::with_capacity(input.len());
    let mut map: Vec<usize> = Vec::with_capacity(input.len() + 1);
    for (byte_idx, ch) in input.char_indices() {
        let folded = fold_char(ch);
        for folded_byte in 0..folded.len() {
            map.push(byte_idx);
            let _ = folded_byte;
        }
        out.push_str(&folded);
    }
    map.push(input.len());
    (out, map)
}

/// Converts a folded byte range back to an original byte range.
pub fn folded_range_to_original(map: &[usize], start: usize, end: usize) -> (usize, usize) {
    if map.is_empty() {
        return (0, 0);
    }
    let s = map.get(start).copied().unwrap_or(*map.last().unwrap_or(&0));
    let e = map.get(end).copied().unwrap_or(*map.last().unwrap_or(&0));
    (s, e.max(s))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn folds_turkish_and_accented_text() {
        assert_eq!(fold_text("İSTİSNA"), "istisna");
        assert_eq!(fold_text("İstisna"), "istisna");
        assert_eq!(fold_text("ISTISNA"), "istisna");
        assert_eq!(
            fold_text("Öğrenci Şükrü Çağrı Işık"),
            "ogrenci sukru cagri isik"
        );
        assert_eq!(fold_text("Café"), "cafe");
    }

    #[test]
    fn fold_with_map_maps_back_to_original_bytes() {
        let input = "İstisna çok güzel";
        let (folded, map) = fold_with_map(input);
        assert_eq!(folded, "istisna cok guzel");
        let pos = folded.find("cok").unwrap();
        let (start, end) = folded_range_to_original(&map, pos, pos + 3);
        assert_eq!(&input[start..end], "çok");
    }
}
