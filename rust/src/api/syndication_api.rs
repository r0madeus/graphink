use anyhow::Result;

use crate::feeds::{ics, parser, readability};

#[derive(Clone, Debug)]
pub struct RssEnclosureData {
    pub url: String,
    pub mime_type: Option<String>,
    pub length_bytes: Option<i64>,
}

#[derive(Clone, Debug)]
pub struct RssItemData {
    pub id: String,
    pub feed_id: String,
    pub title: String,
    pub guid: Option<String>,
    pub url: Option<String>,
    pub author: Option<String>,
    pub published_at_ms: Option<i64>,
    pub fetched_at_ms: i64,
    pub summary: String,
    pub content_html: String,
    pub content_markdown: String,
    pub enclosure: Option<RssEnclosureData>,
    pub categories: Vec<String>,
}

#[derive(Clone, Debug)]
pub struct ParsedFeedData {
    pub format: String,
    pub title: String,
    pub site_url: Option<String>,
    pub description: Option<String>,
    pub items: Vec<RssItemData>,
}

#[derive(Clone, Debug)]
pub struct RssDiscoveredLink {
    pub url: String,
    pub mime_type: String,
    pub title: Option<String>,
}

#[derive(Clone, Debug)]
pub struct IcsDateData {
    pub year: i32,
    pub month: i32,
    pub day: i32,
    pub hour: i32,
    pub minute: i32,
    pub second: i32,
    pub is_utc: bool,
    pub is_date_only: bool,
}

#[derive(Clone, Debug)]
pub struct IcsEventData {
    pub id: String,
    pub title: String,
    pub start: IcsDateData,
    pub end: Option<IcsDateData>,
    pub all_day: bool,
    pub description: String,
    pub location: String,
    pub subscription_id: Option<String>,
    pub calendar_name: String,
    pub rrule: Option<String>,
}

#[derive(Clone, Debug)]
pub struct IcsBuildEvent {
    pub id: String,
    pub title: String,
    pub start: IcsDateData,
    pub end: Option<IcsDateData>,
    pub all_day: bool,
    pub description: String,
    pub location: String,
    pub rrule: Option<String>,
}

#[flutter_rust_bridge::frb(sync)]
pub fn rss_parse(
    raw: String,
    feed_id: String,
    feed_url: Option<String>,
    now_ms: i64,
) -> Result<ParsedFeedData> {
    parser::parse_feed(&raw, &feed_id, feed_url.as_deref(), now_ms)
}

#[flutter_rust_bridge::frb(sync)]
pub fn rss_discover_feeds_from_html(
    html: String,
    page_url: String,
) -> Result<Vec<RssDiscoveredLink>> {
    Ok(parser::discover_feeds_from_html(&html, &page_url))
}

#[flutter_rust_bridge::frb(sync)]
pub fn rss_parse_feed_date(raw: String) -> Option<i64> {
    parser::parse_feed_date(Some(&raw))
}

#[flutter_rust_bridge::frb(sync)]
pub fn rss_warm_up() {
    readability::warm_up();
}

#[flutter_rust_bridge::frb(sync)]
pub fn rss_extract_main_content_html(html: String) -> String {
    readability::extract_main_content_html(&html)
}

#[flutter_rust_bridge::frb(sync)]
pub fn rss_html_to_markdown(html: String, base_url: Option<String>) -> String {
    readability::html_to_markdown(&html, base_url.as_deref())
}

#[flutter_rust_bridge::frb(sync)]
pub fn rss_extract_markdown_from_page(html: String, base_url: Option<String>) -> String {
    readability::extract_markdown_from_page(&html, base_url.as_deref())
}

#[flutter_rust_bridge::frb(sync)]
pub fn ics_parse(
    raw: String,
    subscription_id: String,
    calendar_name: String,
) -> Result<Vec<IcsEventData>> {
    Ok(ics::parse_ics(&raw, &subscription_id, &calendar_name))
}

#[flutter_rust_bridge::frb(sync)]
pub fn ics_build(
    events: Vec<IcsBuildEvent>,
    calendar_name: String,
    stamp_utc: String,
) -> Result<String> {
    Ok(ics::build_ics(&events, &calendar_name, &stamp_utc))
}
