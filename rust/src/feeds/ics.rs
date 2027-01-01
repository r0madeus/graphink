use std::collections::HashMap;
use std::sync::OnceLock;

use regex::Regex;
use sha1::{Digest, Sha1};

use crate::api::syndication_api::{IcsBuildEvent, IcsDateData, IcsEventData};

struct IcsProperty {
    name: String,
    params: HashMap<String, String>,
    value: String,
}

fn unfold(raw: &str) -> Vec<String> {
    let unified = raw.replace("\r\n", "\n").replace('\r', "\n");
    let mut output: Vec<String> = Vec::new();
    for line in unified.split('\n') {
        if (line.starts_with(' ') || line.starts_with('\t')) && !output.is_empty() {
            let last = output.last_mut().unwrap();
            last.push_str(&line[1..]);
        } else {
            output.push(line.to_string());
        }
    }
    output
}

fn parse_property_line(line: &str) -> Option<IcsProperty> {
    let index = line.find(':')?;
    if index == 0 {
        return None;
    }
    let head = &line[..index];
    let value = line[index + 1..].to_string();
    let mut parts = head.split(';');
    let name = parts.next()?.trim().to_ascii_uppercase();
    if name.is_empty() {
        return None;
    }
    let mut params = HashMap::new();
    for part in parts {
        if let Some((key, val)) = part.split_once('=') {
            let key = key.trim().to_ascii_uppercase();
            if key.is_empty() {
                continue;
            }
            let val = val.trim().replace('"', "");
            params.insert(key, val);
        }
    }
    Some(IcsProperty {
        name,
        params,
        value,
    })
}

fn days_in_month(year: i32, month: i32) -> i32 {
    match month {
        1 | 3 | 5 | 7 | 8 | 10 | 12 => 31,
        4 | 6 | 9 | 11 => 30,
        2 => {
            let leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;
            if leap {
                29
            } else {
                28
            }
        }
        _ => 0,
    }
}

fn valid_date(year: i32, month: i32, day: i32) -> bool {
    (1..=12).contains(&month) && day >= 1 && day <= days_in_month(year, month)
}

pub fn parse_ics_datetime(raw: &str, _all_day_hint: bool) -> Option<IcsDateData> {
    let value = raw.trim();
    if value.is_empty() {
        return None;
    }
    if value.len() == 8 && value.chars().all(|c| c.is_ascii_digit()) {
        let year = value[0..4].parse::<i32>().ok()?;
        let month = value[4..6].parse::<i32>().ok()?;
        let day = value[6..8].parse::<i32>().ok()?;
        if !valid_date(year, month, day) {
            return None;
        }
        return Some(IcsDateData {
            year,
            month,
            day,
            hour: 0,
            minute: 0,
            second: 0,
            is_utc: false,
            is_date_only: true,
        });
    }
    static RE: OnceLock<Regex> = OnceLock::new();
    let re = RE
        .get_or_init(|| Regex::new(r"^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})(Z)?$").unwrap());
    let caps = re.captures(value)?;
    let year = caps.get(1)?.as_str().parse::<i32>().ok()?;
    let month = caps.get(2)?.as_str().parse::<i32>().ok()?;
    let day = caps.get(3)?.as_str().parse::<i32>().ok()?;
    let hour = caps.get(4)?.as_str().parse::<i32>().ok()?;
    let minute = caps.get(5)?.as_str().parse::<i32>().ok()?;
    let second = caps.get(6)?.as_str().parse::<i32>().ok()?;
    if !valid_date(year, month, day) {
        return None;
    }
    Some(IcsDateData {
        year,
        month,
        day,
        hour,
        minute,
        second,
        is_utc: caps.get(7).is_some(),
        is_date_only: false,
    })
}

fn unescape_text(raw: &str) -> String {
    raw.replace("\\n", "\n")
        .replace("\\N", "\n")
        .replace("\\,", ",")
        .replace("\\;", ";")
        .replace("\\\\", "\\")
}

fn escape_text(raw: &str) -> String {
    raw.replace('\\', "\\\\")
        .replace("\r\n", "\\n")
        .replace('\n', "\\n")
        .replace(';', "\\;")
        .replace(',', "\\,")
}

fn sha1_hex(input: &str) -> String {
    let mut hasher = Sha1::new();
    hasher.update(input.as_bytes());
    hex::encode(hasher.finalize())
}

fn parse_event(
    props: &HashMap<String, Vec<IcsProperty>>,
    subscription_id: &str,
    calendar_name: &str,
) -> Option<IcsEventData> {
    let dtstart = props.get("DTSTART")?.first()?;
    let start_raw = dtstart.value.trim();
    let is_date_only = dtstart
        .params
        .get("VALUE")
        .map(|v| v.eq_ignore_ascii_case("DATE"))
        .unwrap_or(false)
        || (start_raw.len() == 8 && !start_raw.contains('T'));
    let mut start = parse_ics_datetime(start_raw, is_date_only)?;
    if is_date_only {
        start.is_date_only = true;
    }
    let end = props.get("DTEND").and_then(|list| {
        let prop = list.first()?;
        let hint = is_date_only
            || prop
                .params
                .get("VALUE")
                .map(|v| v.eq_ignore_ascii_case("DATE"))
                .unwrap_or(false);
        let mut parsed = parse_ics_datetime(&prop.value, hint)?;
        if hint {
            parsed.is_date_only = true;
        }
        Some(parsed)
    });
    let uid = props
        .get("UID")
        .and_then(|list| list.first())
        .map(|p| p.value.trim().to_string())
        .filter(|v| !v.is_empty());
    let title = unescape_text(
        props
            .get("SUMMARY")
            .and_then(|list| list.first())
            .map(|p| p.value.trim())
            .unwrap_or(""),
    );
    let description = unescape_text(
        props
            .get("DESCRIPTION")
            .and_then(|list| list.first())
            .map(|p| p.value.trim())
            .unwrap_or(""),
    );
    let location = unescape_text(
        props
            .get("LOCATION")
            .and_then(|list| list.first())
            .map(|p| p.value.trim())
            .unwrap_or(""),
    );
    let rrule = props
        .get("RRULE")
        .and_then(|list| list.first())
        .map(|p| p.value.trim().to_string())
        .filter(|v| !v.is_empty());
    let id_source = match uid.as_deref() {
        Some(uid) if !uid.is_empty() => uid.to_string(),
        _ => format!("{start_raw}|{title}|{description}"),
    };
    let hash = sha1_hex(&id_source);
    let id = format!("ics:{subscription_id}:{}", &hash[..16]);
    Some(IcsEventData {
        id,
        title: if title.is_empty() {
            "(untitled)".to_string()
        } else {
            title
        },
        start,
        end,
        all_day: is_date_only,
        description,
        location,
        subscription_id: Some(subscription_id.to_string()),
        calendar_name: calendar_name.to_string(),
        rrule,
    })
}

pub fn parse_ics(raw: &str, subscription_id: &str, calendar_name: &str) -> Vec<IcsEventData> {
    let lines = unfold(raw);
    let mut events = Vec::new();
    let mut current: Option<HashMap<String, Vec<IcsProperty>>> = None;
    for line in lines {
        let trimmed = line.trim();
        if trimmed.is_empty() {
            continue;
        }
        let upper = trimmed.to_ascii_uppercase();
        if upper == "BEGIN:VEVENT" {
            current = Some(HashMap::new());
            continue;
        }
        if upper == "END:VEVENT" {
            if let Some(props) = current.take() {
                if let Some(event) = parse_event(&props, subscription_id, calendar_name) {
                    events.push(event);
                }
            }
            continue;
        }
        let Some(props) = current.as_mut() else {
            continue;
        };
        if let Some(prop) = parse_property_line(trimmed) {
            props.entry(prop.name.clone()).or_default().push(prop);
        }
    }
    events
}

fn pad(value: i32, width: usize) -> String {
    format!("{value:0width$}")
}

fn ics_date(date: &IcsDateData) -> String {
    format!(
        "{}{}{}",
        pad(date.year, 4),
        pad(date.month, 2),
        pad(date.day, 2)
    )
}

fn ics_local(date: &IcsDateData) -> String {
    format!(
        "{}T{}{}{}",
        ics_date(date),
        pad(date.hour, 2),
        pad(date.minute, 2),
        pad(date.second, 2)
    )
}

fn add_one_hour(date: &IcsDateData) -> IcsDateData {
    let mut next = date.clone();
    next.hour += 1;
    if next.hour >= 24 {
        next.hour -= 24;
        next.day += 1;
        if next.day > days_in_month(next.year, next.month) {
            next.day = 1;
            next.month += 1;
            if next.month > 12 {
                next.month = 1;
                next.year += 1;
            }
        }
    }
    next
}

fn fold_line(line: &str) -> String {
    let chars: Vec<char> = line.chars().collect();
    if chars.len() <= 75 {
        return line.to_string();
    }
    let mut out = String::new();
    let mut remaining = &chars[..];
    let mut first = true;
    while remaining.len() > if first { 75 } else { 74 } {
        let take = if first { 75 } else { 74 };
        if !first {
            out.push_str("\r\n ");
        }
        out.extend(remaining[..take].iter());
        remaining = &remaining[take..];
        first = false;
    }
    if !remaining.is_empty() {
        if !first {
            out.push_str("\r\n ");
        }
        out.extend(remaining.iter());
    }
    out
}

pub fn build_ics(events: &[IcsBuildEvent], calendar_name: &str, stamp_utc: &str) -> String {
    let mut lines: Vec<String> = vec![
        "BEGIN:VCALENDAR".to_string(),
        "VERSION:2.0".to_string(),
        "PRODID:-//Locus//Calendar//EN".to_string(),
        "CALSCALE:GREGORIAN".to_string(),
        "METHOD:PUBLISH".to_string(),
        format!("X-WR-CALNAME:{}", escape_text(calendar_name)),
    ];
    for event in events {
        lines.push("BEGIN:VEVENT".to_string());
        lines.push(format!("UID:{}", escape_text(&event.id)));
        lines.push(format!("DTSTAMP:{stamp_utc}"));
        lines.push(if event.all_day {
            format!("DTSTART;VALUE=DATE:{}", ics_date(&event.start))
        } else {
            format!("DTSTART:{}", ics_local(&event.start))
        });
        if let Some(end) = &event.end {
            lines.push(if event.all_day {
                format!("DTEND;VALUE=DATE:{}", ics_date(end))
            } else {
                format!("DTEND:{}", ics_local(end))
            });
        } else if !event.all_day {
            lines.push(format!("DTEND:{}", ics_local(&add_one_hour(&event.start))));
        }
        lines.push(format!("SUMMARY:{}", escape_text(&event.title)));
        if !event.description.is_empty() {
            lines.push(format!("DESCRIPTION:{}", escape_text(&event.description)));
        }
        if !event.location.is_empty() {
            lines.push(format!("LOCATION:{}", escape_text(&event.location)));
        }
        if let Some(rrule) = event.rrule.as_ref().filter(|r| !r.is_empty()) {
            lines.push(format!("RRULE:{rrule}"));
        }
        lines.push("END:VEVENT".to_string());
    }
    lines.push("END:VCALENDAR".to_string());
    let folded: Vec<String> = lines.iter().map(|line| fold_line(line)).collect();
    format!("{}\r\n", folded.join("\r\n"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_all_day_timed_and_recurring_events() {
        let ics = "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nUID:all-day-1\r\nDTSTART;VALUE=DATE:20270110\r\nSUMMARY;LANGUAGE=tr:Ders\\, Giriş\r\nEND:VEVENT\r\nBEGIN:VEVENT\r\nUID:timed-1\r\nDTSTART:20270111T093000\r\nDTEND:20270111T103000\r\nSUMMARY:Toplantı\r\nDESCRIPTION:Satır 1\\nSatır 2\r\nRRULE:FREQ=WEEKLY;INTERVAL=1;COUNT=3\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n";
        let events = parse_ics(ics, "sub1", "Okul");
        assert_eq!(events.len(), 2);
        assert!(events[0].all_day);
        assert_eq!(events[0].title, "Ders, Giriş");
        assert_eq!(events[0].calendar_name, "Okul");
        assert_eq!(events[1].start.hour, 9);
        assert_eq!(events[1].start.minute, 30);
        assert!(events[1].description.contains('\n'));
        assert_eq!(
            events[1].rrule.as_deref(),
            Some("FREQ=WEEKLY;INTERVAL=1;COUNT=3")
        );

        let built = build_ics(
            &events
                .iter()
                .map(|e| IcsBuildEvent {
                    id: e.id.clone(),
                    title: e.title.clone(),
                    start: e.start.clone(),
                    end: e.end.clone(),
                    all_day: e.all_day,
                    description: e.description.clone(),
                    location: e.location.clone(),
                    rrule: e.rrule.clone(),
                })
                .collect::<Vec<_>>(),
            "Locus",
            "20270101T000000Z",
        );
        assert!(built.contains("BEGIN:VCALENDAR"));
        assert!(built.contains("DTSTART;VALUE=DATE:20270110"));
        assert!(built.contains("RRULE:FREQ=WEEKLY;INTERVAL=1;COUNT=3"));
        let round = parse_ics(&built, "sub1", "");
        assert_eq!(round.len(), 2);
    }
}
