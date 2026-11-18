//! The sender's Apple account, from the validation record it sends with
//! every `/Ask`: a CMS SignedData blob that must chain to Apple Root CA.
//! Its `altDsID` is the account ID the sender's TLS client certificate
//! names, so it stays the same across the account's devices and renewals.

use anyhow::{Context, Result, bail};
use openssl::cms::{CMSOptions, CmsContentInfo};
use openssl::x509::store::{X509Store, X509StoreBuilder};
use openssl::x509::{X509, X509PurposeId};

const APPLE_ROOT_CA: &[u8] = include_bytes!("../apple-root-ca.der");

pub struct Verifier {
    store: X509Store,
}

impl Verifier {
    pub fn new() -> Result<Self> {
        let mut store = X509StoreBuilder::new()?;
        store.add_cert(X509::from_der(APPLE_ROOT_CA)?)?;
        store.set_purpose(X509PurposeId::ANY)?;
        Ok(Verifier {
            store: store.build(),
        })
    }

    /// The account ID of a record Apple signed, or why there's none.
    pub fn account(&self, record: &[u8]) -> Result<String> {
        let mut cms = CmsContentInfo::from_der(record).context("not a CMS blob")?;
        let mut content = Vec::new();
        cms.verify(
            None,
            Some(&self.store),
            None,
            Some(&mut content),
            CMSOptions::empty(),
        )
        .context("not signed by Apple")?;
        let value = plist::Value::from_reader(std::io::Cursor::new(content))
            .context("the signed content isn't a property list")?;
        match value
            .as_dictionary()
            .and_then(|d| d.get("altDsID"))
            .and_then(|v| v.as_string())
        {
            Some(id) if !id.is_empty() => Ok(id.to_string()),
            _ => bail!("the record names no account"),
        }
    }
}
