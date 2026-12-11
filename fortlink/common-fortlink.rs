// FortLink: codice di installazione dal nome del file scaricato, es. "FortLink-K7Q29XMB4T.exe"
// (anche "FortLink-K7Q29XMB4T (1).exe"). Il codice arriva al server API nel sysinfo come
// preset-note "FL:<codice>" e il portale assegna il PC al cliente/sede del codice.
#[cfg(windows)]
fn fortlink_nome_exe() -> Option<String> {
    let mut exe = std::env::current_exe().ok()?.to_string_lossy().to_string();
    if let Ok(p) = std::env::var(PORTABLE_APPNAME_RUNTIME_ENV_KEY) {
        exe = p;
    }
    Some(std::path::Path::new(&exe).file_name()?.to_string_lossy().to_uppercase())
}

#[cfg(windows)]
fn fortlink_codice_da_nome_exe() -> Option<String> {
    let nome = fortlink_nome_exe()?;
    let resto = nome.strip_prefix("FORTLINK-")?;
    let codice: String = resto.chars().take_while(|c| c.is_ascii_alphanumeric()).collect();
    if codice.len() == 10 && codice.chars().any(|c| c.is_ascii_digit()) {
        Some(codice)
    } else {
        None
    }
}

// FortLink: su Linux il codice di installazione lo scrive lo script di installazione
// (installa-linux.sh) in /etc/fortlink/codice: vale per .deb, .rpm e AppImage.
#[cfg(target_os = "linux")]
fn fortlink_codice_da_file() -> Option<String> {
    let testo = std::fs::read_to_string("/etc/fortlink/codice").ok()?;
    let codice = testo.trim().to_uppercase();
    if codice.len() == 10
        && codice.chars().all(|c| c.is_ascii_alphanumeric())
        && codice.chars().any(|c| c.is_ascii_digit())
    {
        Some(codice)
    } else {
        None
    }
}

// FortLink: "FortLink-Assistenza.exe" = assistenza rapida (come QuickSupport): solo connessioni
// in entrata, nessuna installazione, accesso solo con clic di conferma (niente password).
#[cfg(windows)]
fn fortlink_assistenza_rapida() -> bool {
    fortlink_nome_exe().map_or(false, |n| n.starts_with("FORTLINK-ASSISTENZA"))
}

// FortLink: aggiornamento automatico (29/11/2026).
// Numero di build scritto in compilazione (FORTLINK_BUILD = numero dell'esecuzione GitHub).
pub fn fortlink_build() -> u32 {
    option_env!("FORTLINK_BUILD")
        .and_then(|s| s.trim().parse().ok())
        .unwrap_or(0)
}

// FortLink 1.0 (11/12/2026): versione mostrata alle persone, "1.0.<build>". I numeri tecnici
// restano invariati: 1.5.3 nel protocollo con gli altri PC, "0.0.<build>" negli aggiornamenti.
pub fn fortlink_versione() -> String {
    format!("1.0.{}", fortlink_build())
}

// Legge la build pubblicata da Infoservice (aggiornata dallo script della VPS): se e' piu'
// nuova imposta l'URL della release GitHub fortlink-b<N>. I file vengono poi accettati solo
// se i metadati sono firmati con la chiave FortLink (update_metadata.rs) e lo SHA-256 coincide.
// Funzione bloccante: va chiamata fuori da un runtime tokio (thread dell'aggiornatore).
pub fn fortlink_check_update() -> ResultType<()> {
    const URL: &str = "https://fortlink.infoservicelab.it/aggiornamenti/ultima.json";
    let client = crate::hbbs_http::create_http_client_with_url_strict(URL)?;
    let resp = client
        .get(URL)
        .timeout(std::time::Duration::from_secs(30))
        .send()?;
    if !resp.status().is_success() {
        hbb_common::bail!("controllo aggiornamenti FortLink: HTTP {}", resp.status());
    }
    let testo = resp.text()?;
    if testo.len() > 4096 {
        hbb_common::bail!("controllo aggiornamenti FortLink: risposta troppo grande");
    }
    let v: serde_json::Value = serde_json::from_str(&testo)?;
    let build = v["build"].as_u64().unwrap_or(0);
    let mut url = SOFTWARE_UPDATE_URL.lock().unwrap();
    if build > fortlink_build() as u64 && build <= 65535 {
        *url = format!(
            "https://github.com/infoserviceIT/fortlink/releases/tag/fortlink-b{}",
            build
        );
        log::info!("FortLink: build {} disponibile (installata {})", build, fortlink_build());
    } else {
        *url = String::new();
    }
    Ok(())
}

// FortLink: passaggio automatico al WebSocket (30/11/2026).
// Se il server non ha mai risposto alla registrazione UDP (firewall che bloccano l'UDP o
// riconoscono RustDesk), il client attiva il WebSocket su 443 e riparte. Il flag
// "fortlink-ws-auto" ricorda che l'ha fatto lui: a ogni avvio del servizio si riprova l'UDP,
// cosi' su una rete normale si torna alla connessione diretta (P2P).
const FORTLINK_WS_AUTO: &str = "fortlink-ws-auto";
const FORTLINK_WS_AUTO_FAILS: i64 = 4;

pub fn fortlink_ws_auto_reset() {
    if config::Config::get_option(FORTLINK_WS_AUTO) == "Y" {
        config::Config::set_option("allow-websocket".to_owned(), "".to_owned());
        config::Config::set_option(FORTLINK_WS_AUTO.to_owned(), "".to_owned());
        log::info!("FortLink: WebSocket automatico azzerato, riprovo l'UDP");
    }
}

pub fn fortlink_ws_auto_switch(fails: i64) -> bool {
    if fails < FORTLINK_WS_AUTO_FAILS || config::use_ws() || crate::is_udp_disabled() {
        return false;
    }
    config::Config::set_option("allow-websocket".to_owned(), "Y".to_owned());
    config::Config::set_option(FORTLINK_WS_AUTO.to_owned(), "Y".to_owned());
    log::warn!("FortLink: nessuna risposta UDP dopo {} tentativi, passo al WebSocket", fails);
    true
}

// FortLink: Wake-on-LAN su comando del server API (30/11/2026).
// La risposta all'heartbeat puo' contenere "fortlink_wol": [MAC...]; questo PC fa da ponte e
// invia il magic packet nella sua rete locale. Arriva solo dal server API configurato (forzato).
#[cfg(not(target_os = "ios"))]
pub fn fortlink_wol(macs: &serde_json::Value) {
    let Some(list) = macs.as_array() else {
        return;
    };
    let interfaces = default_net::get_interfaces();
    for mac in list.iter().filter_map(|m| m.as_str()).take(16) {
        let Ok(mac_addr) = mac.parse::<wol::MacAddr>() else {
            log::warn!("FortLink WoL: MAC non valido {mac}");
            continue;
        };
        log::info!("FortLink WoL: accensione richiesta per {mac}");
        for interface in &interfaces {
            for ipv4 in &interface.ipv4 {
                if ipv4.addr.is_loopback() {
                    continue;
                }
                let da = Some(std::net::IpAddr::V4(ipv4.addr));
                // broadcast generale e broadcast della sottorete (es. 192.168.1.255): alcuni
                // sistemi mandano il primo solo sull'interfaccia predefinita
                allow_err!(wol::send_wol(mac_addr, None, da));
                if (8..=30).contains(&ipv4.prefix_len) {
                    let maschera = u32::MAX << (32 - ipv4.prefix_len as u32);
                    let bcast = std::net::Ipv4Addr::from(u32::from(ipv4.addr) | !maschera);
                    allow_err!(wol::send_wol(mac_addr, Some(std::net::IpAddr::V4(bcast)), da));
                }
            }
        }
    }
}

// FortLink: reti locali di questo PC per la scelta del PC ponte del Wake-on-LAN (10/12/2026).
// Solo le interfacce con un gateway (reti vere, non adattatori virtuali), formato "ip/prefisso".
// Il server API le confronta con l'IP locale del PC da accendere: il magic packet non
// attraversa i router, quindi il ponte deve stare nella stessa sottorete.
#[cfg(not(target_os = "ios"))]
pub fn fortlink_reti() -> Vec<String> {
    default_net::get_interfaces()
        .into_iter()
        .filter(|i| i.gateway.is_some())
        .flat_map(|i| i.ipv4.into_iter())
        .filter(|n| !n.addr.is_loopback() && !n.addr.is_link_local() && (8..=30).contains(&n.prefix_len))
        .map(|n| format!("{}/{}", n.addr, n.prefix_len))
        .take(8)
        .collect()
}

// FortLink: configurazione integrata (server, chiave, API, nome app).
// Applicata a ogni avvio prima di qualsiasi custom client.
pub fn apply_fortlink_builtin() {
    // Su Linux (dalla b16) anche comando, servizio systemd (fortlink.service), cartelle
    // (/usr/share/fortlink, ~/.config/fortlink) e processi si chiamano "fortlink":
    // i pacchetti vengono rinominati da fortlink/linux-ripacchetta.sh.
    *config::APP_NAME.write().unwrap() = "FortLink".to_owned();
    #[cfg(target_os = "linux")]
    {
        if let Some(codice) = fortlink_codice_da_file() {
            let v = format!("FL:{}", codice);
            if config::Config::get_option("preset-note") != v {
                config::Config::set_option("preset-note".to_owned(), v);
            }
        }
    }
    #[cfg(windows)]
    {
        if let Some(codice) = fortlink_codice_da_nome_exe() {
            let v = format!("FL:{}", codice);
            if config::Config::get_option("preset-note") != v {
                config::Config::set_option("preset-note".to_owned(), v);
            }
        }
    }
    #[cfg(windows)]
    let assistenza_rapida = fortlink_assistenza_rapida();
    #[cfg(not(windows))]
    let assistenza_rapida = false;
    if assistenza_rapida {
        let mut h = config::HARD_SETTINGS.write().unwrap();
        h.insert("conn-type".to_owned(), "incoming".to_owned());
        h.insert("disable-installation".to_owned(), "Y".to_owned());
    }
    let mut s = config::OVERWRITE_SETTINGS.write().unwrap();
    if assistenza_rapida {
        s.insert("approve-mode".to_owned(), "click".to_owned());
    } else {
        // aggiornamento automatico sempre attivo sui client installati
        s.insert("allow-auto-update".to_owned(), "Y".to_owned());
    }
    s.insert("custom-rendezvous-server".to_owned(), "fortlink.infoservicelab.it".to_owned());
    s.insert("key".to_owned(), "VKrZNULB0xERO79HUApQDY6SYz4AoRuOGGF2F0a4+eQ=".to_owned());
    s.insert("api-server".to_owned(), "https://fortlink.infoservicelab.it".to_owned());
}

