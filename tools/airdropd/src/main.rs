//! AirDrop for the desktop, on owlyd's radio: receives from iPhones,
//! asks about senders it doesn't trust, and routes what arrives.

mod daemon;
mod identity;
mod ipc;
mod notify;
mod radio;
mod receive;
mod route;
mod send;
mod store;

use std::path::PathBuf;
use std::time::Duration;

use anyhow::{Context, Result};
use futures_util::StreamExt;
use tokio::signal::unix::{SignalKind, signal};
use tokio::sync::{mpsc, watch};

use daemon::{Daemon, Msg};

#[tokio::main]
async fn main() -> Result<()> {
    tracing_subscriber::fmt()
        .with_env_filter(
            tracing_subscriber::EnvFilter::try_from_default_env().unwrap_or_else(|_| "info".into()),
        )
        .with_ansi(false)
        .without_time()
        .init();
    rustls::crypto::ring::default_provider()
        .install_default()
        .map_err(|_| anyhow::anyhow!("a rustls crypto provider is already installed"))?;

    let name = name()?;
    let home = PathBuf::from(std::env::var_os("HOME").context("no HOME")?);
    let state_dir = std::env::var_os("XDG_STATE_HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|| home.join(".local/state"))
        .join("airdropd");
    let runtime = PathBuf::from(std::env::var_os("XDG_RUNTIME_DIR").context("no XDG_RUNTIME_DIR")?);
    let downloads = downloads(&home).await;
    std::fs::create_dir_all(&downloads)?;

    let store = store::Store::open(&state_dir)?;
    let verifier = identity::Verifier::new()?;
    let (tx, mut rx) = mpsc::channel(64);
    let (snapshot, snapshots) = watch::channel(serde_json::Value::Null);
    let (stop, stopped) = watch::channel(false);
    let (want, wanted) = watch::channel(false);

    let notes = match notifications(tx.clone()).await {
        Ok(proxy) => Some(proxy),
        Err(e) => {
            tracing::warn!("no notifications: {e:#}");
            None
        }
    };
    let radio = tokio::spawn(radio::supervise(tx.clone(), wanted, stopped));
    let socket = runtime.join("airdropd.sock");
    {
        let tx = tx.clone();
        let socket = socket.clone();
        tokio::spawn(async move {
            if let Err(e) = ipc::serve(&socket, tx, snapshots).await {
                tracing::error!("socket: {e:#}");
            }
        });
    }
    {
        let tx = tx.clone();
        tokio::spawn(async move {
            let mut tick = tokio::time::interval(Duration::from_secs(1));
            loop {
                tick.tick().await;
                if tx.send(Msg::Tick).await.is_err() {
                    break;
                }
            }
        });
    }

    let mut daemon = Daemon::new(
        tx,
        name,
        state_dir,
        runtime.join("airdropd"),
        downloads,
        store,
        verifier,
        notes,
        snapshot,
        want,
    );
    let mut term = signal(SignalKind::terminate())?;
    loop {
        tokio::select! {
            Some(msg) = rx.recv() => daemon.handle(msg).await,
            _ = term.recv() => break,
            _ = tokio::signal::ctrl_c() => break,
        }
    }
    tracing::info!("giving the radio back");
    let _ = stop.send(true);
    let _ = tokio::time::timeout(Duration::from_secs(20), radio).await;
    let _ = std::fs::remove_file(socket);
    Ok(())
}

/// `--name NAME`, else the host name: what the phone lists.
fn name() -> Result<String> {
    let mut args = std::env::args().skip(1);
    while let Some(arg) = args.next() {
        if arg == "--name" {
            return args.next().context("--name needs a value");
        }
    }
    Ok(nix::unistd::gethostname()?.to_string_lossy().into_owned())
}

async fn downloads(home: &std::path::Path) -> PathBuf {
    let dir = tokio::process::Command::new("xdg-user-dir")
        .arg("DOWNLOAD")
        .output()
        .await
        .ok()
        .filter(|o| o.status.success())
        .map(|o| String::from_utf8_lossy(&o.stdout).trim().to_string())
        .filter(|d| !d.is_empty() && d != &home.to_string_lossy());
    dir.map(PathBuf::from)
        .unwrap_or_else(|| home.join("Downloads"))
}

async fn notifications(tx: mpsc::Sender<Msg>) -> Result<notify::NotificationsProxy<'static>> {
    let conn = zbus::Connection::session().await?;
    let proxy = notify::NotificationsProxy::new(&conn).await?;
    let mut actions = proxy.receive_action_invoked().await?;
    tokio::spawn(async move {
        while let Some(signal) = actions.next().await {
            let Ok(a) = signal.args() else { continue };
            let msg = Msg::Action {
                note: a.id,
                key: a.action_key.clone(),
            };
            if tx.send(msg).await.is_err() {
                break;
            }
        }
    });
    Ok(proxy)
}
