//! owly-airdrop's receiver and its mDNS announcement on the radio's link.
//! Dropping [`Listening`] withdraws both: the phone no longer lists us.

use std::net::{Ipv6Addr, SocketAddrV6};
use std::path::{Path, PathBuf};
use std::time::Duration;

use anyhow::{Context, Result};
use owly_airdrop::driver::mdns::{Mdns, Registration};
use owly_airdrop::driver::receiver::{Options, Receiver};
use owly_airdrop::driver::tls::Identity;
use owly_airdrop::proto::mdns::{self, RECEIVER_FLAGS, Service};
use owly_airdrop::proto::receiver::Config;
use owlyd::api::LinkInfo;
use tokio::sync::mpsc;
use tokio::task::JoinHandle;

use crate::daemon::Msg;

/// The port owly's receivers use; a host firewall must let it in on awdl0.
const PORT: u16 = 8771;
/// The phone gives up on an unanswered `/Ask` after about 45 s.
pub const ASK_TIMEOUT: Duration = Duration::from_secs(44);

pub struct Listening {
    _registration: Registration,
    forward: JoinHandle<()>,
}

impl Drop for Listening {
    fn drop(&mut self) {
        self.forward.abort();
    }
}

pub async fn listen(
    link: &LinkInfo,
    name: &str,
    state_dir: &Path,
    destination: PathBuf,
    tx: mpsc::Sender<Msg>,
) -> Result<Listening> {
    let (index, addr) = interface(&link.interface)?;
    let identity = Identity::load_or_generate(state_dir).context("receiver TLS identity")?;
    let mut config = Config::new(name);
    config.ask_timeout = ASK_TIMEOUT;
    let (receiver, mut events) = Receiver::bind(
        SocketAddrV6::new(addr, PORT, 0, index),
        &identity,
        Options::new(config, destination),
    )
    .await
    .with_context(|| format!("listening on {}", link.interface))?;
    let server = tokio::spawn(receiver.run());
    let forward = tokio::spawn(async move {
        while let Some(event) = events.recv().await {
            if tx.send(Msg::Receiver(event)).await.is_err() {
                break;
            }
        }
        server.abort();
    });
    let instance = service_id()?;
    let burst = link.announce.map(|a| mdns::Burst {
        count: a.count,
        interval: a.interval,
        pause: a.pause,
    });
    let registration = Mdns::new(index)
        .with_burst(burst)
        .register(Service {
            host: format!("owly-{instance}"),
            instance,
            port: PORT,
            addr,
            flags: RECEIVER_FLAGS,
        })
        .await?;
    Ok(Listening {
        _registration: registration,
        forward,
    })
}

fn interface(name: &str) -> Result<(u32, Ipv6Addr)> {
    let index = nix::net::if_::if_nametoindex(name).with_context(|| name.to_string())?;
    let addr = nix::ifaddrs::getifaddrs()?
        .filter(|a| a.interface_name == name)
        .filter_map(|a| a.address?.as_sockaddr_in6().map(|s| s.ip()))
        .find(|ip| ip.segments()[0] & 0xffc0 == 0xfe80)
        .with_context(|| format!("{name} has no IPv6 link-local address"))?;
    Ok((index, addr))
}

fn service_id() -> Result<String> {
    let mut bytes = [0; 6];
    getrandom::fill(&mut bytes).map_err(|e| anyhow::anyhow!(e.to_string()))?;
    Ok(mdns::service_id(bytes))
}
