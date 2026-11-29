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

// FortLink: configurazione integrata (server, chiave, API, nome app).
// Applicata a ogni avvio prima di qualsiasi custom client.
pub fn apply_fortlink_builtin() {
    // Su Linux il nome interno resta "RustDesk": pacchetti .deb/AppImage, servizio
    // systemd (rustdesk.service) e processi usano quel nome.
    #[cfg(not(target_os = "linux"))]
    {
        *config::APP_NAME.write().unwrap() = "FortLink".to_owned();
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

