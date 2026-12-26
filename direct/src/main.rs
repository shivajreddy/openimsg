//! Windows helper for openimsg's Direct mode. One client owns one profile and one Apple
//! connection. Only display fields cross the pipe; account state and raw errors never do.
#![windows_subsystem = "windows"]

use imsg::apns::{CourierLifecycle, PushIdentity, RsaPrivateKey};
use imsg::messages::{
    IMMessage, IdSigningKey, IdsMessageIdentity, Messenger, ReceivedEvent, TOPIC_MADRID,
    TOPIC_PRIVATE_IDS,
};
use imsg::ngm::NgmIdentity;
use imsg::store::{LocalStore, StoredConversation, StoredMessage};
use serde_json::json;
use std::collections::HashMap;
use std::fs::{self, File};
use std::io::{BufRead, Write};
use std::path::{Path, PathBuf};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

#[derive(serde::Deserialize)]
struct Call {
    op: String,
    profile: String,
    chat: String,
    text: String,
}

fn apple_ns() -> u64 {
    let now = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default();
    (now.as_nanos() as u64).saturating_sub(978_307_200_000_000_000)
}

fn write_reply(data: serde_json::Value) -> std::io::Result<()> {
    let mut out = std::io::stdout().lock();
    writeln!(out, "{data}")?;
    out.flush()
}

fn one_to_one(c: &StoredConversation, me: &str) -> bool {
    !me.is_empty()
        && c.id != me
        && c.group_version.is_none()
        && c.participants.contains(&c.id)
        && c.participants.iter().all(|p| p == &c.id || p == me)
}

/// The account's own address from `config.json`, read the way the imsg CLI reads it.
fn default_handle(dir: &Path) -> Option<String> {
    let config: serde_json::Value =
        serde_json::from_slice(&fs::read(dir.join("config.json")).ok()?).ok()?;
    let s = config["default_handle"].as_str()?.trim();
    if s.starts_with("mailto:") || s.starts_with("tel:") {
        return Some(s.to_owned());
    }
    if s.contains('@') {
        return Some(format!("mailto:{s}"));
    }
    let phone = |c: char| c.is_ascii_digit() || matches!(c, '-' | ' ' | '(' | ')');
    if s.starts_with('+') || s.chars().all(phone) {
        let digits: String = s.chars().filter(|c| c.is_ascii_digit() || *c == '+').collect();
        return (!digits.is_empty()).then(|| format!("tel:{digits}"));
    }
    Some(s.to_owned())
}

struct Session {
    _lifecycle: CourierLifecycle,
    messenger: Messenger,
    ids_cert: Vec<u8>,
    ids_key: RsaPrivateKey,
}

/// Connect with the identity files that `imsg register` keeps in the profile.
fn connect(dir: &Path, handle: &str) -> imsg::Result<Session> {
    let push_file = dir.join("push_identity.json");
    let (cert, key, token, from_json) = match PushIdentity::load_json(&push_file)? {
        Some(push) => {
            let token = Some(push.token).filter(|t| !t.is_empty());
            (push.cert_der, push.key, token, true)
        }
        None => {
            let key = RsaPrivateKey::from_pkcs1_der(&fs::read(dir.join("push_key.der"))?)?;
            let token = fs::read(dir.join("push_token.bin")).ok();
            (fs::read(dir.join("push_cert.der"))?, key, token, false)
        }
    };
    let ids_cert = fs::read(dir.join("ids_cert.der"))?;
    let ids_key = RsaPrivateKey::from_pkcs1_der(&fs::read(dir.join("ids_key.der"))?)?;
    let identity = IdsMessageIdentity::from_der(
        &fs::read(dir.join("msg_ec.der"))?,
        &fs::read(dir.join("msg_rsa.der"))?,
    )?;
    let mut lifecycle = CourierLifecycle::new(cert.clone(), key.clone(), token);
    lifecycle.set_topics(&[
        "com.apple.private.alloy.sms".into(),
        TOPIC_MADRID.into(),
        TOPIC_PRIVATE_IDS.into(),
    ]);
    let courier = lifecycle.connect()?;
    if let Some(token) = lifecycle.token().map(<[u8]>::to_vec) {
        if from_json {
            let push = PushIdentity { key, cert_der: cert, token };
            let _ = push.save_json(&push_file);
        } else {
            let _ = fs::write(dir.join("push_token.bin"), token);
        }
    }
    let mut messenger = Messenger::new(courier, identity, handle.to_owned())?;
    if let Some(ngm) = NgmIdentity::load_json(&dir.join("ngm_identity.json"))? {
        messenger.set_ngm(ngm);
    }
    Ok(Session { _lifecycle: lifecycle, messenger, ids_cert, ids_key })
}

/// On Windows `LocalStore` overwrites its file in place, so a crash could truncate the profile.
/// Give it a private folder to write to, and let [`save`] swap each finished file in.
fn open_live(profile: &Path) -> imsg::Result<LocalStore> {
    let dir = profile.join(".openimsg");
    let staged = dir.join("store.json");
    fs::create_dir_all(&dir)?;
    fs::copy(profile.join("store.json"), &staged)?;
    let store = LocalStore::open(&dir);
    fs::remove_file(staged)?;
    store
}

fn save(store: &LocalStore, profile: &Path) -> imsg::Result<()> {
    let staged = store.dir().join("store.json");
    store.save()?;
    File::options().write(true).open(&staged)?.sync_all()?;
    Ok(fs::rename(staged, profile.join("store.json"))?)
}

fn serve() -> Result<(), &'static str> {
    let mut lines = std::io::stdin().lock().lines();
    let mut call: Call = serde_json::from_str(&lines.next().ok_or("input")?.map_err(|_| "input")?)
        .map_err(|_| "input")?;
    let dir = PathBuf::from(&call.profile);
    let file = dir.join("store.json");
    if !dir.is_absolute() || !file.is_file() {
        return Err("profile");
    }
    if file.metadata().map_err(|_| "profile")?.len() > 32 << 20 {
        return Err("large");
    }
    let live = match call.op.as_str() {
        "preview" => false,
        "connect" => true,
        _ => return Err("input"),
    };
    let _lock;
    let mut me = String::new();
    if live {
        me = default_handle(&dir).unwrap_or_default();
        if me.is_empty() || !dir.join("ids_cert.der").is_file() {
            return Err("account");
        }
        _lock = File::options()
            .create(true)
            .write(true)
            .truncate(false)
            // The first builds used this name. Sharing it keeps two versions out of one profile.
            .open(dir.join("wisp.lock"))
            .map_err(|_| "locked")?;
        _lock.try_lock().map_err(|_| "locked")?;
    }
    #[derive(serde::Deserialize)]
    struct Header {
        schema_version: u32,
    }
    let header: Header = serde_json::from_reader(std::io::BufReader::new(
        File::open(&file).map_err(|_| "profile")?,
    ))
    .map_err(|_| "profile")?;
    if header.schema_version != 1 {
        return Err("profile");
    }
    let mut store = if live { open_live(&dir) } else { LocalStore::open(&dir) }
        .map_err(|_| "profile")?;
    let mut session = if live {
        let mut session = connect(&dir, &me).map_err(|_| "connect")?;
        store
            .restore_messenger(&mut session.messenger)
            .map_err(|_| "profile")?;
        Some(session)
    } else {
        None
    };
    loop {
        let reply = match call.op.as_str() {
            "preview" | "connect" | "chats" => {
                let mut rows = store.conversations();
                rows.sort_by_key(|c| std::cmp::Reverse(c.last_message_ns));
                let chats: Vec<_> = rows
                    .into_iter()
                    .take(80)
                    .map(|c| {
                        json!({
                            "id":c.id, "display_name":c.display_name, "participants":c.participants,
                            "unread_count":c.unread_count, "one_to_one":one_to_one(c, &me)
                        })
                    })
                    .collect();
                json!({"chats":chats})
            }
            "history" => {
                let messages: Vec<_> = store.messages_for_chat(&call.chat).into_iter().rev()
                    .take(60).map(|m| json!({
                        "guid":m.guid, "sender":m.sender, "unsent":m.unsent,
                        "text":m.text.as_ref().filter(|_| !m.unsent && m.verified != Some(false)),
                        "is_from_me":m.is_from_me, "timestamp_ns":m.timestamp_ns, "verified":m.verified
                    })).collect();
                json!({"messages":messages})
            }
            "poll" | "send" => {
                let session = session.as_mut().ok_or("readonly")?;
                let signer = IdSigningKey::Rsa {
                    key: &session.ids_key,
                    cert_der: &session.ids_cert,
                };
                let messenger = &mut session.messenger;
                let mut changed = false;
                let mut rejected = false;
                if call.op == "send" {
                    let peer = &call.chat;
                    if call.text.trim().is_empty()
                        || call.text.len() > 16384
                        || !store
                            .conversations()
                            .iter()
                            .any(|c| c.id == *peer && one_to_one(c, &me))
                    {
                        return Err("readonly");
                    }
                    let members = vec![peer.clone(), me.clone()];
                    let mut msg = IMMessage::new_text(&call.text, members.clone(), me.clone());
                    msg.group_id = store.get_or_create_group_id(&members);
                    let targets = messenger
                        .query_devices(&members, &signer)
                        .map_err(|_| "send")?;
                    if !targets.iter().any(|t| t.participant == *peer) {
                        return Err("send");
                    }
                    let sent = messenger.send_message_to_devices(&msg, &targets);
                    if let Ok(guid) = &sent {
                        store.upsert_message(StoredMessage {
                            guid: guid.clone(),
                            chat_id: peer.clone(),
                            sender: me.clone(),
                            text: Some(call.text),
                            timestamp_ns: Some(apple_ns()),
                            is_from_me: true,
                            ..Default::default()
                        });
                    }
                    changed = true;
                    rejected = sent.is_err();
                } else {
                    let events = messenger
                        .poll_messages_with_signer(
                            Duration::from_millis(125),
                            &HashMap::new(),
                            Some(&signer),
                        )
                        .map_err(|_| "offline")?;
                    for ev in events {
                        changed |= store.apply_event(&ev);
                        match ev {
                            ReceivedEvent::Message { msg, .. } => {
                                // Live events lack the timestamp used to order CloudKit history.
                                if let Some(mut m) = store.get_message(&msg.id).cloned() {
                                    m.timestamp_ns = Some(apple_ns());
                                    store.upsert_message(m);
                                }
                            }
                            ReceivedEvent::SendConfirm { status, .. } if status != 0 => {
                                rejected = true
                            }
                            ReceivedEvent::Error { .. }
                            | ReceivedEvent::RegistrationRefreshRequired { .. }
                            | ReceivedEvent::KeyMismatch { .. } => rejected = true,
                            _ => {}
                        }
                    }
                }
                if changed {
                    store.snapshot_messenger(messenger).map_err(|_| "save")?;
                    save(&store, &dir).map_err(|_| "save")?;
                }
                if rejected {
                    return Err("rejected");
                }
                json!({"changed":changed})
            }
            _ => return Err("input"),
        };
        write_reply(reply).map_err(|_| "output")?;
        let Some(next) = lines.next() else {
            return Ok(());
        };
        call = serde_json::from_str(&next.map_err(|_| "input")?).map_err(|_| "input")?;
    }
}

fn main() {
    if let Err(code) = serve() {
        let _ = write_reply(json!({"error":code}));
        std::process::exit(1);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn profile(name: &str) -> PathBuf {
        let dir = std::env::temp_dir().join(format!("openimsg-{name}-{}", std::process::id()));
        fs::create_dir_all(&dir).unwrap();
        dir
    }

    #[test]
    fn each_save_replaces_the_store_and_leaves_no_copy_behind() {
        let dir = profile("save");
        fs::copy("sample/store.json", dir.join("store.json")).unwrap();
        let mut store = open_live(&dir).unwrap();
        for guid in ["first", "second"] {
            store.upsert_message(StoredMessage { guid: guid.into(), ..Default::default() });
            save(&store, &dir).unwrap();
        }
        let saved = LocalStore::open(&dir).unwrap();
        assert!(saved.get_message("first").is_some() && saved.get_message("second").is_some());
        assert!(saved.conversations().len() >= 2, "kept the existing chats");
        assert_eq!(fs::read_dir(dir.join(".openimsg")).unwrap().count(), 0);
        fs::remove_dir_all(dir).unwrap();
    }

    #[test]
    fn handles_match_the_imsg_cli() {
        let dir = profile("handle");
        for (raw, want) in [
            ("me@example.com", Some("mailto:me@example.com")),
            (" +1 (555) 010-0101 ", Some("tel:+15550100101")),
            ("tel:+15550101", Some("tel:+15550101")),
            ("", None),
        ] {
            fs::write(dir.join("config.json"), json!({"default_handle":raw}).to_string()).unwrap();
            assert_eq!(default_handle(&dir).as_deref(), want, "{raw}");
        }
        fs::remove_dir_all(dir).unwrap();
    }
}
