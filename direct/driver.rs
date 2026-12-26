// Compiled alongside ehmo/imsg's private CLI helpers. One client owns one LocalStore
// and courier. Only display fields go across the pipe; no account state or raw errors.
use std::io::{BufRead, Write};

#[derive(serde::Deserialize)]
struct Call {
    op: String,
    profile: String,
    chat: String,
    text: String,
}

fn apple_ns() -> u64 {
    let now = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap_or_default();
    (now.as_nanos() as u64).saturating_sub(978_307_200_000_000_000)
}

fn write_reply(data: serde_json::Value) -> std::io::Result<()> {
    let mut out = std::io::stdout().lock();
    writeln!(out, "{data}")?;
    out.flush()
}

fn one_to_one(c: &imsg::store::StoredConversation, me: &str) -> bool {
    !me.is_empty()
        && c.id != me
        && c.group_version.is_none()
        && c.participants.contains(&c.id)
        && c.participants.iter().all(|p| p == &c.id || p == me)
}

fn serve() -> std::result::Result<(), &'static str> {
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
        me = load_config(&dir)
            .default_handle
            .map(|h| normalize_handle(&h))
            .unwrap_or_default();
        if me.is_empty() || !dir.join("ids_cert.der").is_file() {
            return Err("account");
        }
        _lock = std::fs::File::options()
            .create(true)
            .write(true)
            .truncate(false)
            // Share the profile lock with previous versions to avoid concurrent writes.
            .open(dir.join("wisp.lock"))
            .map_err(|_| "locked")?;
        _lock.try_lock().map_err(|_| "locked")?;
    }
    #[derive(serde::Deserialize)]
    struct Header {
        schema_version: u32,
    }
    let header: Header = serde_json::from_reader(std::io::BufReader::new(
        std::fs::File::open(&file).map_err(|_| "profile")?,
    ))
    .map_err(|_| "profile")?;
    if header.schema_version != 1 {
        return Err("profile");
    }
    let mut store = LocalStore::open(&dir).map_err(|_| "profile")?;
    let mut session = if live {
        let mut bundle = open_courier_bundle(&dir, &me).map_err(|_| "connect")?;
        store
            .restore_messenger(&mut bundle.messenger)
            .map_err(|_| "profile")?;
        Some(bundle)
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
                let bundle = session.as_mut().ok_or("readonly")?;
                let signer = IdSigningKey::Rsa {
                    key: &bundle.ids_key,
                    cert_der: &bundle.ids_cert,
                };
                let messenger = &mut bundle.messenger;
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
                    let mut msg = imsg::messages::IMMessage::new_text(
                        &call.text,
                        members.clone(),
                        me.clone(),
                    );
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
                    store.save().map_err(|_| "save")?;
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
