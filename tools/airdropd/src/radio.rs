//! Takes owlyd's radio while it's wanted (AirDrop on, or something being
//! sent) and gives it back otherwise, taking it again if the link is lost.
//! The radio is only taken when radio.toml names its station: without one,
//! owly would take the first Wi-Fi card, the one carrying the internet.

use std::time::{Duration, Instant};

use anyhow::{Context, Result};
use futures_util::StreamExt;
use owlyd::api::{self, LinkInfo, RadioProxy};
use tokio::sync::{mpsc, watch};

use crate::daemon::Msg;

pub enum Status {
    Off,
    Starting,
    Up(LinkInfo),
    Down(String),
}

const RADIO_TOML: &str = "/etc/owly/radio.toml";

enum Ended {
    Released,
    Lost(String),
}

pub async fn supervise(
    tx: mpsc::Sender<Msg>,
    mut want: watch::Receiver<bool>,
    mut shutdown: watch::Receiver<bool>,
) {
    let Some(station) = station() else {
        let reason = format!("{RADIO_TOML} names no station (the Wi-Fi card for AirDrop)");
        tracing::error!("{reason}");
        let _ = tx.send(Msg::Radio(Status::Down(reason))).await;
        return;
    };
    let mut backoff = Duration::from_secs(2);
    loop {
        while !*want.borrow_and_update() {
            let _ = tx.send(Msg::Radio(Status::Off)).await;
            tokio::select! {
                changed = want.changed() => if changed.is_err() { return },
                _ = shutdown.changed() => return,
            }
        }
        if *shutdown.borrow() {
            return;
        }
        let _ = tx.send(Msg::Radio(Status::Starting)).await;
        let started = Instant::now();
        let ended = hold(&tx, &mut want, &mut shutdown).await;
        unmanage(&station).await;
        if *shutdown.borrow() {
            return;
        }
        let reason = match ended {
            Ok(Ended::Released) => {
                backoff = Duration::from_secs(2);
                continue;
            }
            Ok(Ended::Lost(reason)) => reason,
            Err(e) => format!("{e:#}"),
        };
        let reason = with_hint(reason, &station);
        tracing::warn!("radio down: {reason}");
        let _ = tx.send(Msg::Radio(Status::Down(reason))).await;
        if started.elapsed() > Duration::from_secs(120) {
            backoff = Duration::from_secs(2);
        }
        tokio::select! {
            () = tokio::time::sleep(backoff) => {}
            _ = want.changed() => {}
            _ = shutdown.changed() => return,
        }
        backoff = (backoff * 2).min(Duration::from_secs(60));
    }
}

/// One lease, until it's no longer wanted or owlyd ends it.
async fn hold(
    tx: &mpsc::Sender<Msg>,
    want: &mut watch::Receiver<bool>,
    shutdown: &mut watch::Receiver<bool>,
) -> Result<Ended> {
    let conn = api::connect(None).await.context("owlyd can't be reached")?;
    let radio = RadioProxy::new(&conn).await?;
    let mut states = radio.receive_radio_state().await?;
    let (lease, link) = radio
        .acquire(0)
        .await
        .map_err(|e| match api::api_error(&e) {
            Some((_, message)) => anyhow::anyhow!(message),
            None => e.into(),
        })?;
    let link = LinkInfo::from_dict(&link).context("owlyd gave no link")?;
    tracing::info!("radio up on {} (lease {lease})", link.interface);
    let _ = tx.send(Msg::Radio(Status::Up(link))).await;
    loop {
        tokio::select! {
            Some(s) = states.next() => {
                let Ok(a) = s.args() else { continue };
                if a.lease == lease && a.state == "idle" {
                    return Ok(Ended::Lost(a.reason));
                }
            }
            _ = want.changed() => {
                if !*want.borrow() {
                    radio.release(lease).await?;
                    tracing::info!("radio given back");
                    return Ok(Ended::Released);
                }
            }
            _ = shutdown.changed() => {
                if *shutdown.borrow() {
                    radio.release(lease).await?;
                    return Ok(Ended::Released);
                }
            }
        }
    }
}

/// A card whose firmware can't be loaded refuses to come up with EBUSY
/// until its USB device is reset.
fn with_hint(reason: String, station: &str) -> String {
    if !reason.contains("Device or resource busy") {
        return reason;
    }
    let usb = std::fs::canonicalize(format!("/sys/class/net/{station}/device/.."))
        .ok()
        .and_then(|dir| {
            let vendor = std::fs::read_to_string(dir.join("idVendor")).ok()?;
            let product = std::fs::read_to_string(dir.join("idProduct")).ok()?;
            Some(format!("{}:{}", vendor.trim(), product.trim()))
        });
    match usb {
        Some(id) => {
            format!("{reason}. The card may be stuck: replug it, or run `sudo usbreset {id}`")
        }
        None => format!("{reason}. The card may be stuck: replug it"),
    }
}

/// owlyd hands the station back to NetworkManager when a lease ends; it
/// must never be NetworkManager's.
async fn unmanage(station: &str) {
    let status = tokio::process::Command::new("nmcli")
        .args(["device", "set", station, "managed", "no"])
        .status()
        .await;
    if !matches!(status, Ok(s) if s.success()) {
        tracing::warn!("couldn't keep NetworkManager off {station}");
    }
}

fn station() -> Option<String> {
    let text = std::fs::read_to_string(RADIO_TOML).ok()?;
    text.lines().find_map(|line| {
        let (key, value) = line.split('#').next()?.split_once('=')?;
        let value = value.trim().trim_matches('"');
        (key.trim() == "station" && !value.is_empty()).then(|| value.to_string())
    })
}
