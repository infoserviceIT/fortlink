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
    }
    s.insert("custom-rendezvous-server".to_owned(), "fortlink.infoservicelab.it".to_owned());
    s.insert("key".to_owned(), "VKrZNULB0xERO79HUApQDY6SYz4AoRuOGGF2F0a4+eQ=".to_owned());
    s.insert("api-server".to_owned(), "https://fortlink.infoservicelab.it".to_owned());
}

