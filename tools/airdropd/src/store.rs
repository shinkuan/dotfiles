//! What outlives a restart, in `$XDG_STATE_HOME/airdropd/`: whether
//! receiving is on, and the accounts whose transfers are taken without
//! asking. Account IDs identify a person, so this stays out of dotfiles.

use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

use anyhow::Result;
use serde::{Deserialize, Serialize};

#[derive(Clone, Serialize, Deserialize)]
pub struct Trusted {
    pub account: String,
    pub name: String,
    pub added: u64,
}

#[derive(Serialize, Deserialize)]
struct Saved {
    enabled: bool,
    trusted: Vec<Trusted>,
    #[serde(default)]
    last_target: Option<String>,
}

impl Default for Saved {
    fn default() -> Self {
        Saved {
            enabled: true,
            trusted: Vec::new(),
            last_target: None,
        }
    }
}

pub struct Store {
    path: PathBuf,
    saved: Saved,
}

impl Store {
    pub fn open(dir: &Path) -> Result<Self> {
        std::fs::create_dir_all(dir)?;
        let path = dir.join("state.json");
        let saved = match std::fs::read(&path) {
            Ok(bytes) => serde_json::from_slice(&bytes)?,
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => Saved::default(),
            Err(e) => return Err(e.into()),
        };
        Ok(Store { path, saved })
    }

    pub fn enabled(&self) -> bool {
        self.saved.enabled
    }

    pub fn trusted(&self) -> &[Trusted] {
        &self.saved.trusted
    }

    pub fn is_trusted(&self, account: &str) -> bool {
        self.saved.trusted.iter().any(|t| t.account == account)
    }

    pub fn last_target(&self) -> Option<&str> {
        self.saved.last_target.as_deref()
    }

    pub fn set_last_target(&mut self, name: &str) -> Result<()> {
        if self.saved.last_target.as_deref() == Some(name) {
            return Ok(());
        }
        self.saved.last_target = Some(name.to_string());
        self.save()
    }

    pub fn set_enabled(&mut self, enabled: bool) -> Result<()> {
        self.saved.enabled = enabled;
        self.save()
    }

    pub fn trust(&mut self, account: &str, name: &str) -> Result<()> {
        match self.saved.trusted.iter_mut().find(|t| t.account == account) {
            Some(t) => t.name = name.to_string(),
            None => self.saved.trusted.push(Trusted {
                account: account.to_string(),
                name: name.to_string(),
                added: now(),
            }),
        }
        self.save()
    }

    pub fn forget(&mut self, account: &str) -> Result<()> {
        self.saved.trusted.retain(|t| t.account != account);
        self.save()
    }

    fn save(&self) -> Result<()> {
        let tmp = self.path.with_extension("json.tmp");
        std::fs::write(&tmp, serde_json::to_vec_pretty(&self.saved)?)?;
        std::fs::rename(&tmp, &self.path)?;
        Ok(())
    }
}

pub fn now() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0)
}
