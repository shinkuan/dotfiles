//! The daemon's state, owned by one task that every other part messages:
//! the radio supervisor, the receiver, notification actions and clients.

use std::collections::{BTreeMap, HashMap, VecDeque};
use std::path::PathBuf;
use std::time::{Duration, Instant};

use anyhow::Result;
use owly_airdrop::driver::receiver::{ReceiverEvent, Request};
use owly_airdrop::proto::messages::{AskFile, Offer};
use owlyd::api::LinkInfo;
use serde::Serialize;
use serde_json::{Value, json};
use tokio::sync::{mpsc, oneshot, watch};

use crate::identity::Verifier;
use crate::ipc::Command;
use crate::notify::{self, Note, NotificationsProxy};
use crate::radio::Status;
use crate::receive::{self, Listening};
use crate::route;
use crate::send::{self, Job, Outcome, Payload, Target};
use crate::store::{self, Store};

pub enum Msg {
    Radio(Status),
    Receiver(ReceiverEvent),
    Action { note: u32, key: String },
    Ipc(Command, oneshot::Sender<Value>),
    Tick,
    Found { id: u64, target: Target },
    BrowseDone { id: u64 },
    Progress { id: u64, sent: u64, total: u64 },
    Sent { id: u64, outcome: Outcome },
}

/// How long a prompt stays answerable, inside the phone's own wait.
const PROMPT: Duration = Duration::from_secs(40);
const RECENT: usize = 20;
/// How long a finished send stays on show.
const SENT_SHOWN: Duration = Duration::from_secs(30);

#[derive(Serialize, Clone)]
#[serde(tag = "kind", rename_all = "lowercase")]
enum OfferView {
    Files { files: Vec<FileView> },
    Urls { urls: Vec<String> },
}

#[derive(Serialize, Clone)]
struct FileView {
    name: String,
    #[serde(rename = "type")]
    file_type: String,
    size: Option<u64>,
}

struct Pending {
    request: Request,
    sender: String,
    model: String,
    account: Option<String>,
    offer: OfferView,
    files: Vec<AskFile>,
    deadline: Instant,
    expires: u64,
    note: Option<u32>,
}

struct Transfer {
    sender: String,
    files: Vec<AskFile>,
}

struct Outgoing {
    id: u64,
    summary: String,
    payload: Payload,
    dir: Option<PathBuf>,
    targets: Vec<Target>,
    browse: Option<Job>,
    job: Option<Job>,
    status: &'static str,
    to: Option<String>,
    sent: u64,
    total: u64,
    error: Option<String>,
    finished: Option<Instant>,
}

impl Drop for Outgoing {
    fn drop(&mut self) {
        if let Some(dir) = &self.dir {
            let _ = std::fs::remove_dir_all(dir);
        }
    }
}

#[derive(Serialize, Clone)]
struct Recent {
    time: u64,
    sender: String,
    kind: &'static str,
    detail: Vec<String>,
}

pub struct Daemon {
    pub tx: mpsc::Sender<Msg>,
    pub name: String,
    pub state_dir: PathBuf,
    pub runtime: PathBuf,
    pub downloads: PathBuf,
    pub store: Store,
    pub verifier: Verifier,
    pub notes: Option<NotificationsProxy<'static>>,
    pub snapshot: watch::Sender<Value>,
    pub want: watch::Sender<bool>,
    radio: (&'static str, Option<String>),
    link: Option<LinkInfo>,
    listening: Option<Listening>,
    pending: BTreeMap<u64, Pending>,
    transfers: HashMap<u64, Transfer>,
    prompts: HashMap<u32, u64>,
    opens: HashMap<u32, PathBuf>,
    recent: VecDeque<Recent>,
    outgoing: Option<Outgoing>,
    next_out: u64,
}

impl Daemon {
    #[allow(clippy::too_many_arguments)]
    pub fn new(
        tx: mpsc::Sender<Msg>,
        name: String,
        state_dir: PathBuf,
        runtime: PathBuf,
        downloads: PathBuf,
        store: Store,
        verifier: Verifier,
        notes: Option<NotificationsProxy<'static>>,
        snapshot: watch::Sender<Value>,
        want: watch::Sender<bool>,
    ) -> Self {
        Daemon {
            tx,
            name,
            state_dir,
            runtime,
            downloads,
            store,
            verifier,
            notes,
            snapshot,
            want,
            radio: ("starting", None),
            link: None,
            listening: None,
            pending: BTreeMap::new(),
            transfers: HashMap::new(),
            prompts: HashMap::new(),
            opens: HashMap::new(),
            recent: VecDeque::new(),
            outgoing: None,
            next_out: 1,
        }
    }

    pub async fn handle(&mut self, msg: Msg) {
        match msg {
            Msg::Radio(status) => self.on_radio(status).await,
            Msg::Receiver(event) => self.on_receiver(event).await,
            Msg::Action { note, key } => self.on_action(note, &key).await,
            Msg::Ipc(command, reply) => {
                let answer = self.on_command(command).await;
                let _ = reply.send(answer);
            }
            Msg::Tick => self.expire().await,
            Msg::Found { id, target } => self.on_found(id, target),
            Msg::BrowseDone { id } => {
                if let Some(o) = self.outgoing.as_mut().filter(|o| o.id == id) {
                    o.browse = None;
                }
            }
            Msg::Progress { id, sent, total } => {
                if let Some(o) = self.outgoing.as_mut().filter(|o| o.id == id) {
                    o.status = "sending";
                    o.sent = sent;
                    o.total = total.max(o.total);
                }
            }
            Msg::Sent { id, outcome } => self.on_sent(id, outcome).await,
        }
        let wanted =
            self.store.enabled() || self.outgoing.as_ref().is_some_and(|o| o.finished.is_none());
        self.want
            .send_if_modified(|w| std::mem::replace(w, wanted) != wanted);
        let _ = self.snapshot.send(self.view());
    }

    async fn on_radio(&mut self, status: Status) {
        match status {
            Status::Off => {
                self.radio = ("off", None);
                self.link = None;
                self.listening = None;
                self.drop_prompts().await;
            }
            Status::Starting => self.radio = ("starting", None),
            Status::Up(link) => {
                self.radio = ("up", None);
                self.link = Some(link);
                self.relisten().await;
                if self.outgoing.as_ref().is_some_and(|o| {
                    o.status == "choosing" && o.browse.is_none() && o.finished.is_none()
                }) && let Err(e) = self.start_browse()
                {
                    tracing::warn!("browsing: {e}");
                }
            }
            Status::Down(reason) => {
                self.radio = ("down", Some(reason));
                self.link = None;
                self.listening = None;
                self.drop_prompts().await;
                if let Some(o) = self.outgoing.as_mut() {
                    o.browse = None;
                    if o.job.take().is_some() {
                        o.status = "failed";
                        o.error = Some("the radio went down".into());
                        o.finished = Some(Instant::now());
                    }
                }
            }
        }
    }

    async fn relisten(&mut self) {
        self.listening = None;
        let Some(link) = self.link.as_ref().filter(|_| self.store.enabled()) else {
            return;
        };
        match receive::listen(
            link,
            &self.name,
            &self.state_dir,
            self.downloads.clone(),
            self.tx.clone(),
        )
        .await
        {
            Ok(l) => {
                tracing::info!("receiving as {:?}", self.name);
                self.listening = Some(l);
            }
            Err(e) => {
                tracing::error!("can't receive: {e:#}");
                self.radio = ("error", Some(format!("{e:#}")));
            }
        }
    }

    async fn on_receiver(&mut self, event: ReceiverEvent) {
        match event {
            ReceiverEvent::Discovered { .. } => {}
            ReceiverEvent::Request(request) => self.on_request(request).await,
            ReceiverEvent::Withdrawn { id } => {
                if let Some(p) = self.pending.remove(&id) {
                    self.close(p.note).await;
                }
                self.transfers.remove(&id);
            }
            ReceiverEvent::Urls { id, urls } => {
                let sender = self
                    .transfers
                    .remove(&id)
                    .map(|t| t.sender)
                    .unwrap_or_default();
                self.on_urls(sender, urls).await;
            }
            ReceiverEvent::Received { id, paths } => {
                let Some(t) = self.transfers.remove(&id) else {
                    return;
                };
                self.on_files(t, paths).await;
            }
            ReceiverEvent::Failed { id, reason } => {
                let sender = self
                    .transfers
                    .remove(&id)
                    .map(|t| t.sender)
                    .unwrap_or_default();
                tracing::warn!("transfer from {sender:?} failed: {reason}");
                let body = format!("The transfer from {} failed", notify::escape(&sender));
                self.tell(body, &[]).await;
                self.remember(sender, "failed", vec![reason]);
            }
        }
    }

    async fn on_request(&mut self, request: Request) {
        let ask = &request.ask;
        let account = match ask
            .sender_record
            .as_deref()
            .map(|r| self.verifier.account(r))
        {
            Some(Ok(account)) => Some(account),
            Some(Err(e)) => {
                tracing::warn!(
                    "{:?}'s record doesn't verify: {e:#}",
                    ask.sender_computer_name
                );
                None
            }
            None => None,
        };
        let (offer, files) = match &ask.offer {
            Offer::Files(files) => (
                OfferView::Files {
                    files: files
                        .iter()
                        .map(|f| FileView {
                            name: f.name.clone(),
                            file_type: f.file_type.clone(),
                            size: f.size,
                        })
                        .collect(),
                },
                files.clone(),
            ),
            Offer::Urls(urls) => (OfferView::Urls { urls: urls.clone() }, Vec::new()),
        };
        let sender = ask.sender_computer_name.clone();
        let model = ask.sender_model_name.clone();
        let id = request.id;
        if account.as_deref().is_some_and(|a| self.store.is_trusted(a)) {
            tracing::info!("taking a transfer from {sender:?}, a trusted account");
            if let Some(a) = &account {
                let _ = self.store.trust(a, &sender);
            }
            self.transfers.insert(id, Transfer { sender, files });
            request.accept();
            return;
        }
        let body = format!(
            "{}{} wants to send:\n{}",
            notify::escape(&sender),
            if account.is_some() {
                ""
            } else {
                " (Apple account not verified)"
            },
            describe(&offer)
        );
        let actions: &[(&str, &str)] = if account.is_some() {
            &[
                ("once", "Accept once"),
                ("always", "Always accept"),
                ("decline", "Decline"),
            ]
        } else {
            &[("once", "Accept once"), ("decline", "Decline")]
        };
        let note = self
            .notify(Note {
                body,
                actions,
                sticky: true,
            })
            .await;
        if let Some(n) = note {
            self.prompts.insert(n, id);
        }
        self.pending.insert(
            id,
            Pending {
                request,
                sender,
                model,
                account,
                offer,
                files,
                deadline: Instant::now() + PROMPT,
                expires: store::now() + PROMPT.as_secs(),
                note,
            },
        );
    }

    async fn answer(&mut self, id: u64, answer: &str) -> Result<(), String> {
        let Some(p) = self.pending.remove(&id) else {
            return Err("no such request".into());
        };
        self.close(p.note).await;
        match answer {
            "once" | "always" => {
                if answer == "always" {
                    match &p.account {
                        Some(a) => self.store.trust(a, &p.sender).map_err(|e| e.to_string())?,
                        None => {
                            p.request.decline();
                            return Err("the sender's Apple account isn't verified".into());
                        }
                    }
                }
                self.transfers.insert(
                    id,
                    Transfer {
                        sender: p.sender,
                        files: p.files,
                    },
                );
                p.request.accept();
            }
            _ => p.request.decline(),
        }
        Ok(())
    }

    async fn on_urls(&mut self, sender: String, urls: Vec<String>) {
        if let Err(e) = route::copy(&urls.join("\n")).await {
            tracing::warn!("clipboard: {e:#}");
        }
        let mut lines = Vec::new();
        for url in &urls {
            if route::is_web(url) {
                match route::open(url).await {
                    Ok(()) => lines.push(format!("Opened {}", notify::escape(url))),
                    Err(e) => {
                        tracing::warn!("opening a link: {e:#}");
                        lines.push(format!("Copied {}", notify::escape(url)));
                    }
                }
            } else {
                lines.push(format!("Copied, not opened: {}", notify::escape(url)));
            }
        }
        self.tell(
            format!(
                "Link from {}\n{}",
                notify::escape(&sender),
                lines.join("\n")
            ),
            &[],
        )
        .await;
        self.remember(sender, "urls", urls);
    }

    async fn on_files(&mut self, t: Transfer, paths: Vec<PathBuf>) {
        if route::is_text(&t.files) && paths.len() == 1 {
            match route::text_to_clipboard(&paths[0]).await {
                Ok(text) => {
                    let preview: String = text.chars().take(120).collect();
                    let body = format!(
                        "Text from {} copied to the clipboard\n{}",
                        notify::escape(&t.sender),
                        notify::escape(&preview)
                    );
                    self.tell(body, &[]).await;
                    self.remember(t.sender, "text", vec![preview]);
                    return;
                }
                Err(e) => tracing::warn!("text to the clipboard: {e:#}"),
            }
        }
        let names: Vec<String> = paths
            .iter()
            .filter_map(|p| p.file_name().map(|n| n.to_string_lossy().into_owned()))
            .collect();
        let body = format!(
            "{1} from {0} saved to Downloads\n{2}",
            notify::escape(&t.sender),
            match names.len() {
                1 => "1 file".to_string(),
                n => format!("{n} files"),
            },
            names
                .iter()
                .map(|n| notify::escape(n))
                .collect::<Vec<_>>()
                .join("\n")
        );
        let target = if paths.len() == 1 {
            paths[0].clone()
        } else {
            self.downloads.clone()
        };
        if let Some(note) = self.tell(body, &[("default", "Open")]).await {
            self.opens.insert(note, target);
        }
        self.remember(
            t.sender,
            "files",
            paths.iter().map(|p| p.display().to_string()).collect(),
        );
    }

    async fn on_action(&mut self, note: u32, key: &str) {
        if let Some(id) = self.prompts.remove(&note) {
            if let Err(e) = self.answer(id, key).await {
                tracing::warn!("answering {id}: {e}");
            }
        } else if let Some(path) = self.opens.remove(&note)
            && let Err(e) = route::open(&path.to_string_lossy()).await
        {
            tracing::warn!("opening {}: {e:#}", path.display());
        }
    }

    async fn on_command(&mut self, command: Command) -> Value {
        let result = match command {
            Command::Status | Command::Watch => return self.view(),
            Command::SetEnabled { enabled } => match self.store.set_enabled(enabled) {
                Ok(()) => {
                    if !enabled {
                        self.drop_prompts().await;
                    }
                    self.relisten().await;
                    Ok(())
                }
                Err(e) => Err(e.to_string()),
            },
            Command::Answer { id, answer } => self.answer(id, &answer).await,
            Command::Forget { account } => self.store.forget(&account).map_err(|e| e.to_string()),
            Command::Stage { files, url, text } => self.stage(files, url, text).await,
            Command::Send { to } => self.start_send(&to),
            Command::Browse => self.start_browse(),
            Command::Cancel => {
                self.outgoing = None;
                Ok(())
            }
        };
        match result {
            Ok(()) => json!({ "ok": true }),
            Err(e) => json!({ "ok": false, "error": e }),
        }
    }

    async fn expire(&mut self) {
        let now = Instant::now();
        if self
            .outgoing
            .as_ref()
            .and_then(|o| o.finished)
            .is_some_and(|f| now.duration_since(f) > SENT_SHOWN)
        {
            self.outgoing = None;
        }
        let late: Vec<u64> = self
            .pending
            .iter()
            .filter(|(_, p)| p.deadline <= now)
            .map(|(id, _)| *id)
            .collect();
        for id in late {
            if let Some(p) = self.pending.remove(&id) {
                self.close(p.note).await;
                p.request.decline();
                self.remember(p.sender, "expired", Vec::new());
            }
        }
    }

    async fn stage(
        &mut self,
        files: Option<Vec<String>>,
        url: Option<String>,
        text: Option<String>,
    ) -> Result<(), String> {
        let id = self.next_out;
        self.next_out += 1;
        let mut dir = None;
        let (payload, summary) = match (files, url, text) {
            (Some(files), None, None) if !files.is_empty() => {
                let paths: Vec<PathBuf> = files.iter().map(PathBuf::from).collect();
                if let Some(p) = paths.iter().find(|p| !p.is_absolute() || !p.exists()) {
                    return Err(format!("{} isn't there", p.display()));
                }
                let summary = match paths.as_slice() {
                    [one] => one
                        .file_name()
                        .map(|n| n.to_string_lossy().into_owned())
                        .unwrap_or_default(),
                    many => format!("{} files", many.len()),
                };
                (Payload::Files(paths), summary)
            }
            (None, Some(url), None) => {
                (Payload::Url(url.trim().to_string()), url.trim().to_string())
            }
            (None, None, Some(text))
                if route::is_web(&text) && !text.trim().contains(char::is_whitespace) =>
            {
                (
                    Payload::Url(text.trim().to_string()),
                    text.trim().to_string(),
                )
            }
            (None, None, Some(text)) if !text.is_empty() => {
                let d = self.runtime.join("out").join(id.to_string());
                std::fs::create_dir_all(&d).map_err(|e| e.to_string())?;
                let file = d.join("Text.txt");
                std::fs::write(&file, &text).map_err(|e| e.to_string())?;
                dir = Some(d);
                let summary: String = text.trim().chars().take(40).collect();
                (Payload::Files(vec![file]), format!("“{summary}”"))
            }
            _ => return Err("give one of files, url or text".into()),
        };
        self.outgoing = Some(Outgoing {
            id,
            summary,
            payload,
            dir,
            targets: Vec::new(),
            browse: None,
            job: None,
            status: "choosing",
            to: None,
            sent: 0,
            total: 0,
            error: None,
            finished: None,
        });
        if self.link.is_some() {
            self.start_browse()
        } else {
            Ok(())
        }
    }

    fn start_browse(&mut self) -> Result<(), String> {
        let radio_up = self.link.is_some();
        let tx = self.tx.clone();
        let Some(o) = self.outgoing.as_mut() else {
            return Err("nothing to send".into());
        };
        if !radio_up {
            return Err("the radio is down".into());
        }
        o.browse = Some(send::browse(o.id, tx).map_err(|e| format!("owly browse: {e}"))?);
        Ok(())
    }

    fn on_found(&mut self, id: u64, target: Target) {
        let own = self.link.as_ref().map(|l| l.address.clone());
        let Some(o) = self.outgoing.as_mut().filter(|o| o.id == id) else {
            return;
        };
        if own.is_some_and(|a| target.addr.contains(&a))
            || o.targets.iter().any(|t| t.name == target.name)
        {
            return;
        }
        o.targets.push(target);
    }

    fn start_send(&mut self, to: &str) -> Result<(), String> {
        let tx = self.tx.clone();
        let Some(o) = self.outgoing.as_mut() else {
            return Err("nothing to send".into());
        };
        if o.job.is_some() {
            return Err("already sending".into());
        }
        let name = o
            .targets
            .iter()
            .find(|t| t.instance == to || t.name == to)
            .map(|t| t.name.clone())
            .unwrap_or_else(|| to.to_string());
        o.browse = None;
        o.job = Some(send::send(o.id, to, &o.payload, tx).map_err(|e| format!("owly send: {e}"))?);
        o.status = "looking";
        o.to = Some(name.clone());
        o.sent = 0;
        o.total = 0;
        o.error = None;
        o.finished = None;
        let _ = self.store.set_last_target(&name);
        Ok(())
    }

    async fn on_sent(&mut self, id: u64, outcome: Outcome) {
        let Some(o) = self.outgoing.as_mut().filter(|o| o.id == id) else {
            return;
        };
        o.job = None;
        o.finished = Some(Instant::now());
        let to = notify::escape(o.to.as_deref().unwrap_or("the receiver"));
        let summary = notify::escape(&o.summary);
        let body = match outcome {
            Outcome::Delivered => {
                o.status = "delivered";
                format!("Sent {summary} to {to}")
            }
            Outcome::Declined => {
                o.status = "declined";
                format!("{to} declined {summary}")
            }
            Outcome::Failed(error) => {
                o.status = "failed";
                let hint = if error.contains("/Discover") {
                    "\nSet the iPhone's AirDrop to Everyone for 10 Minutes, and keep it unlocked."
                } else {
                    ""
                };
                let body = format!(
                    "Couldn't send {summary} to {to}: {}{hint}",
                    notify::escape(&error)
                );
                o.error = Some(error);
                body
            }
        };
        self.tell(body, &[]).await;
    }

    async fn drop_prompts(&mut self) {
        for (_, p) in std::mem::take(&mut self.pending) {
            self.close(p.note).await;
            p.request.decline();
        }
        self.transfers.clear();
    }

    async fn notify(&self, note: Note<'_>) -> Option<u32> {
        let proxy = self.notes.as_ref()?;
        match notify::send(proxy, note).await {
            Ok(id) => Some(id),
            Err(e) => {
                tracing::warn!("notification: {e:#}");
                None
            }
        }
    }

    async fn tell(&self, body: String, actions: &[(&str, &str)]) -> Option<u32> {
        self.notify(Note {
            body,
            actions,
            sticky: false,
        })
        .await
    }

    async fn close(&mut self, note: Option<u32>) {
        let Some(n) = note else { return };
        self.prompts.remove(&n);
        if let Some(proxy) = &self.notes {
            let _ = proxy.close_notification(n).await;
        }
    }

    fn remember(&mut self, sender: String, kind: &'static str, detail: Vec<String>) {
        self.recent.push_front(Recent {
            time: store::now(),
            sender,
            kind,
            detail,
        });
        self.recent.truncate(RECENT);
    }

    fn view(&self) -> Value {
        json!({
            "name": self.name,
            "enabled": self.store.enabled(),
            "radio": { "state": self.radio.0, "error": self.radio.1 },
            "receiving": self.listening.is_some(),
            "pending": self.pending.iter().map(|(id, p)| json!({
                "id": id,
                "sender": p.sender,
                "model": p.model,
                "verified": p.account.is_some(),
                "offer": p.offer,
                "expires": p.expires,
            })).collect::<Vec<_>>(),
            "trusted": self.store.trusted(),
            "recent": self.recent,
            "lastTarget": self.store.last_target(),
            "outgoing": self.outgoing.as_ref().map(|o| json!({
                "id": o.id,
                "summary": o.summary,
                "targets": o.targets,
                "browsing": o.browse.is_some(),
                "status": o.status,
                "to": o.to,
                "sent": o.sent,
                "total": o.total,
                "error": o.error,
            })),
        })
    }
}

fn describe(offer: &OfferView) -> String {
    match offer {
        OfferView::Urls { urls } => urls
            .iter()
            .map(|u| notify::escape(u))
            .collect::<Vec<_>>()
            .join("\n"),
        OfferView::Files { files } => files
            .iter()
            .map(|f| match f.size {
                Some(s) => format!("{}({})", notify::escape(&f.name), human(s)),
                None => notify::escape(&f.name),
            })
            .collect::<Vec<_>>()
            .join("\n"),
    }
}

fn human(bytes: u64) -> String {
    match bytes {
        b if b >= 1 << 30 => format!("{:.1} GB", b as f64 / (1u64 << 30) as f64),
        b if b >= 1 << 20 => format!("{:.1} MB", b as f64 / (1u64 << 20) as f64),
        b if b >= 1 << 10 => format!("{:.0} KB", b as f64 / 1024.0),
        b => format!("{b} B"),
    }
}
