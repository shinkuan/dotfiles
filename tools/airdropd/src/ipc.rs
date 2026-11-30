//! Clients (the shell, the `airdrop` command) talk JSON lines over
//! `$XDG_RUNTIME_DIR/airdropd.sock`. `{"cmd":"watch"}` streams the state,
//! one object per change; every other command gets one reply.

use std::path::Path;

use anyhow::Result;
use serde::Deserialize;
use serde_json::{Value, json};
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
use tokio::net::{UnixListener, UnixStream};
use tokio::sync::{mpsc, oneshot, watch};

use crate::daemon::Msg;

#[derive(Deserialize)]
#[serde(tag = "cmd", rename_all = "kebab-case")]
pub enum Command {
    Status,
    Watch,
    SetEnabled {
        enabled: bool,
    },
    Answer {
        id: u64,
        answer: String,
    },
    Forget {
        account: String,
    },
    Stage {
        files: Option<Vec<String>>,
        url: Option<String>,
        text: Option<String>,
    },
    Send {
        to: String,
    },
    Browse,
    Cancel,
}

pub async fn serve(
    path: &Path,
    tx: mpsc::Sender<Msg>,
    snapshot: watch::Receiver<Value>,
) -> Result<()> {
    let _ = std::fs::remove_file(path);
    let listener = UnixListener::bind(path)?;
    // A shell that started first may have stopped looking for us.
    let _ = tokio::process::Command::new("qs")
        .args(["-c", "x-shell", "ipc", "call", "airdrop", "reconnect"])
        .stdin(std::process::Stdio::null())
        .stdout(std::process::Stdio::null())
        .stderr(std::process::Stdio::null())
        .status()
        .await;
    loop {
        let (stream, _) = listener.accept().await?;
        let tx = tx.clone();
        let snapshot = snapshot.clone();
        tokio::spawn(async move {
            if let Err(e) = client(stream, tx, snapshot).await {
                tracing::debug!("client: {e:#}");
            }
        });
    }
}

async fn client(
    stream: UnixStream,
    tx: mpsc::Sender<Msg>,
    mut snapshot: watch::Receiver<Value>,
) -> Result<()> {
    let (read, mut write) = stream.into_split();
    let mut lines = BufReader::new(read).lines();
    while let Some(line) = lines.next_line().await? {
        if line.trim().is_empty() {
            continue;
        }
        let command: Command = match serde_json::from_str(&line) {
            Ok(c) => c,
            Err(e) => {
                send(&mut write, &json!({ "ok": false, "error": e.to_string() })).await?;
                continue;
            }
        };
        if matches!(command, Command::Watch) {
            loop {
                let current = snapshot.borrow_and_update().clone();
                send(&mut write, &current).await?;
                snapshot.changed().await?;
            }
        }
        let (reply, answer) = oneshot::channel();
        tx.send(Msg::Ipc(command, reply)).await?;
        send(&mut write, &answer.await?).await?;
    }
    Ok(())
}

async fn send(write: &mut tokio::net::unix::OwnedWriteHalf, value: &Value) -> Result<()> {
    let mut line = serde_json::to_vec(value)?;
    line.push(b'\n');
    write.write_all(&line).await?;
    Ok(())
}
