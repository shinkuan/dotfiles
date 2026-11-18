//! Sending runs owly's own CLI: `owly browse` finds receivers (waking
//! iPhones over BLE) and `owly send` delivers, on the radio this daemon
//! holds. Their output is parsed into messages for the daemon.

use std::path::PathBuf;
use std::process::Stdio;

use anyhow::Result;
use tokio::io::{AsyncBufReadExt, AsyncReadExt, BufReader};
use tokio::process::{Child, Command};
use tokio::sync::mpsc;

use crate::daemon::Msg;

pub enum Payload {
    Files(Vec<PathBuf>),
    Url(String),
}

#[derive(Clone, serde::Serialize)]
pub struct Target {
    pub instance: String,
    pub name: String,
    pub addr: String,
}

pub enum Outcome {
    Delivered,
    Declined,
    Failed(String),
}

/// A running `owly` process, killed when dropped.
pub struct Job(Child);

impl Drop for Job {
    fn drop(&mut self) {
        let _ = self.0.start_kill();
    }
}

pub fn browse(id: u64, tx: mpsc::Sender<Msg>) -> Result<Job> {
    let mut child = Command::new("owly")
        .args(["browse", "--seconds", "30"])
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .kill_on_drop(true)
        .spawn()?;
    let stdout = child.stdout.take().expect("piped stdout");
    tokio::spawn(async move {
        let mut lines = BufReader::new(stdout).lines();
        while let Ok(Some(line)) = lines.next_line().await {
            if let Some(target) = parse_listed(&line) {
                let _ = tx.send(Msg::Found { id, target }).await;
            }
        }
        let _ = tx.send(Msg::BrowseDone { id }).await;
    });
    Ok(Job(child))
}

pub fn send(id: u64, to: &str, payload: &Payload, tx: mpsc::Sender<Msg>) -> Result<Job> {
    let mut command = Command::new("owly");
    command.args(["send", "--to", to, "--seconds", "30"]);
    match payload {
        Payload::Url(url) => {
            command.args(["--url", url]);
        }
        Payload::Files(files) => {
            command.arg("--").args(files);
        }
    }
    let mut child = command
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .kill_on_drop(true)
        .spawn()?;
    let mut stdout = child.stdout.take().expect("piped stdout");
    let stderr = child.stderr.take().expect("piped stderr");
    tokio::spawn(async move {
        let mut out = String::new();
        let (error, _) = tokio::join!(
            progress(id, stderr, tx.clone()),
            stdout.read_to_string(&mut out)
        );
        let last = out
            .lines()
            .rev()
            .find(|l| !l.trim().is_empty())
            .unwrap_or("")
            .trim();
        let outcome = match last {
            "delivered" => Outcome::Delivered,
            "declined" => Outcome::Declined,
            "" => Outcome::Failed(error),
            other => Outcome::Failed(other.strip_prefix("failed: ").unwrap_or(other).to_string()),
        };
        let _ = tx.send(Msg::Sent { id, outcome }).await;
    });
    Ok(Job(child))
}

/// stderr carries `accepted`, `\r<sent> / <total> bytes`, and the error a
/// failed search ends with, which is returned.
async fn progress(
    id: u64,
    mut stderr: tokio::process::ChildStderr,
    tx: mpsc::Sender<Msg>,
) -> String {
    let mut buf = Vec::new();
    let mut chunk = [0u8; 1024];
    let mut last_error = String::new();
    while let Ok(n) = stderr.read(&mut chunk).await {
        if n == 0 {
            break;
        }
        buf.extend_from_slice(&chunk[..n]);
        while let Some(end) = buf.iter().position(|b| *b == b'\r' || *b == b'\n') {
            let line = String::from_utf8_lossy(&buf[..end]).trim().to_string();
            buf.drain(..=end);
            if line == "accepted" {
                let _ = tx
                    .send(Msg::Progress {
                        id,
                        sent: 0,
                        total: 0,
                    })
                    .await;
            } else if let Some((sent, total)) = parse_progress(&line) {
                let _ = tx.send(Msg::Progress { id, sent, total }).await;
            } else if let Some(e) = line.strip_prefix("owly: ") {
                last_error = e.to_string();
            }
        }
    }
    last_error
}

fn parse_progress(line: &str) -> Option<(u64, u64)> {
    let (sent, rest) = line.split_once(" / ")?;
    let total = rest.strip_suffix(" bytes")?;
    Some((sent.trim().parse().ok()?, total.trim().parse().ok()?))
}

/// `<instance> "<name>" (<addr>)`, the name in Rust's `{:?}` quoting.
fn parse_listed(line: &str) -> Option<Target> {
    let (instance, rest) = line.split_once(char::is_whitespace)?;
    let rest = rest.trim_start().strip_prefix('"')?;
    let (quoted, tail) = rest.rsplit_once("\" (")?;
    let addr = tail.strip_suffix(')')?;
    Some(Target {
        instance: instance.to_string(),
        name: unquote(quoted),
        addr: addr.to_string(),
    })
}

fn unquote(s: &str) -> String {
    let mut out = String::new();
    let mut chars = s.chars();
    while let Some(c) = chars.next() {
        if c != '\\' {
            out.push(c);
            continue;
        }
        match chars.next() {
            Some('n') => out.push('\n'),
            Some('t') => out.push('\t'),
            Some('u') => {
                let code: String = chars.by_ref().skip(1).take_while(|c| *c != '}').collect();
                if let Some(c) = u32::from_str_radix(&code, 16).ok().and_then(char::from_u32) {
                    out.push(c);
                }
            }
            Some(other) => out.push(other),
            None => {}
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_browse_lines() {
        let t = parse_listed(r#"3fa9c01b22de   "Jane's \"Phone\"" ([fe80::1%28]:8770)"#).unwrap();
        assert_eq!(t.instance, "3fa9c01b22de");
        assert_eq!(t.name, "Jane's \"Phone\"");
        assert_eq!(t.addr, "[fe80::1%28]:8770");
        let t = parse_listed(r#"02:00:00:00:00:01 "測試手機" ([fe80::2%28]:8770)"#).unwrap();
        assert_eq!(t.instance, "02:00:00:00:00:01");
        assert_eq!(t.name, "測試手機");
        assert!(parse_listed("not a receiver").is_none());
    }

    #[test]
    fn reads_progress() {
        assert_eq!(parse_progress("1200 / 5000 bytes"), Some((1200, 5000)));
        assert_eq!(parse_progress("sending to x"), None);
    }
}
