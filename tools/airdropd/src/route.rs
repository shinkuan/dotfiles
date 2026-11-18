//! Where accepted things go: text to the clipboard, web links to the
//! browser (and the clipboard), everything else stays in Downloads.

use std::path::Path;
use std::process::Stdio;

use anyhow::{Result, bail};
use owly_airdrop::proto::messages::AskFile;
use tokio::io::AsyncWriteExt;

const TEXT_TYPES: &[&str] = &["public.plain-text", "public.utf8-plain-text", "public.text"];
const TEXT_LIMIT: u64 = 1 << 20;

/// iOS sends a text selection as one small plain-text file.
pub fn is_text(files: &[AskFile]) -> bool {
    matches!(files, [f] if TEXT_TYPES.contains(&f.file_type.as_str())
        && f.size.is_some_and(|s| s <= TEXT_LIMIT))
}

/// The file's text, now on the clipboard; the file itself is removed.
pub async fn text_to_clipboard(path: &Path) -> Result<String> {
    let text = tokio::fs::read_to_string(path).await?;
    copy(&text).await?;
    tokio::fs::remove_file(path).await?;
    Ok(text)
}

pub fn is_web(url: &str) -> bool {
    let lower = url.trim_start().to_ascii_lowercase();
    lower.starts_with("https://") || lower.starts_with("http://")
}

pub async fn copy(text: &str) -> Result<()> {
    let mut child = tokio::process::Command::new("wl-copy")
        .stdin(Stdio::piped())
        .spawn()?;
    if let Some(mut stdin) = child.stdin.take() {
        stdin.write_all(text.as_bytes()).await?;
    }
    if !child.wait().await?.success() {
        bail!("wl-copy failed");
    }
    Ok(())
}

/// Opens a file or web link with its default app, in a unit of its own so
/// restarting the daemon doesn't take the app down with it.
pub async fn open(target: &str) -> Result<()> {
    let status = tokio::process::Command::new("app2unit-open-service")
        .arg("--")
        .arg(target)
        .stdin(Stdio::null())
        .status()
        .await?;
    if !status.success() {
        bail!("app2unit-open-service failed");
    }
    Ok(())
}
