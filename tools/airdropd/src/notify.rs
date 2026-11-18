//! Desktop notifications, with actions, over `org.freedesktop.Notifications`.

use std::collections::HashMap;

use anyhow::Result;
use zbus::zvariant::Value;

#[zbus::proxy(
    interface = "org.freedesktop.Notifications",
    default_service = "org.freedesktop.Notifications",
    default_path = "/org/freedesktop/Notifications"
)]
pub trait Notifications {
    #[allow(clippy::too_many_arguments)]
    fn notify(
        &self,
        app_name: &str,
        replaces_id: u32,
        app_icon: &str,
        summary: &str,
        body: &str,
        actions: &[&str],
        hints: HashMap<&str, Value<'_>>,
        expire_timeout: i32,
    ) -> zbus::Result<u32>;

    fn close_notification(&self, id: u32) -> zbus::Result<()>;

    #[zbus(signal)]
    fn action_invoked(&self, id: u32, action_key: String) -> zbus::Result<()>;

    #[zbus(signal)]
    fn notification_closed(&self, id: u32, reason: u32) -> zbus::Result<()>;
}

pub struct Note<'a> {
    pub body: String,
    /// Pairs of action key and label.
    pub actions: &'a [(&'a str, &'a str)],
    pub sticky: bool,
}

pub async fn send(proxy: &NotificationsProxy<'_>, note: Note<'_>) -> Result<u32> {
    let actions: Vec<&str> = note.actions.iter().flat_map(|(k, l)| [*k, *l]).collect();
    let mut hints = HashMap::new();
    hints.insert("desktop-entry", Value::from("airdropd"));
    if note.sticky {
        hints.insert("urgency", Value::from(2u8));
    }
    let timeout = if note.sticky { 0 } else { -1 };
    Ok(proxy
        .notify(
            "AirDrop", 0, "airdrop", "AirDrop", &note.body, &actions, hints, timeout,
        )
        .await?)
}

/// For the body, which notification servers read as markup. Everything a
/// sender names (its device, files, links) passes through here.
pub fn escape(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    for c in text.chars() {
        match c {
            '&' => out.push_str("&amp;"),
            '<' => out.push_str("&lt;"),
            '>' => out.push_str("&gt;"),
            '"' => out.push_str("&quot;"),
            c if c.is_control() && c != '\n' => {}
            '\u{202a}'..='\u{202e}' | '\u{2066}'..='\u{2069}' => {}
            c => out.push(c),
        }
    }
    out
}
