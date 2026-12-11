// FortLink: aggiornamento automatico su Linux (11/12/2026).
//
// Gira nel servizio (root). Una volta al giorno, a sessioni chiuse: legge la build pubblicata
// (fortlink_check_update), verifica i metadati firmati con la chiave FortLink e sceglie il
// pacchetto del gestore installato (deb, rpm, rpm SUSE), lo scarica controllando dimensione e
// SHA-256 e lo installa con apt/dnf/yum/zypper in un'unita' systemd separata: lo script del
// pacchetto ferma e riavvia fortlink.service, che altrimenti chiuderebbe anche l'installazione.

use super::{
    artifact::{get_update_download_file_from_url, verified_update_artifact_from_release_page_url},
    download::ensure_verified_update_artifact,
    DUR_ONE_DAY, INITIAL_CHECK_DELAY, MIN_INTERVAL, RETRY_INTERVAL,
};
use base::config::keys;
use hbb_common::{bail, config, log, ResultType};
use std::{
    os::unix::fs::{MetadataExt, PermissionsExt},
    path::{Path, PathBuf},
    process::Command,
};

const CARTELLA: &str = "/var/cache/fortlink-aggiornamenti";
const PACCHETTO: &str = "fortlink";

pub fn start_auto_update_linux() {
    let avvio = std::thread::Builder::new()
        .name("fortlink-auto-update".to_owned())
        .spawn(|| {
            std::thread::sleep(INITIAL_CHECK_DELAY);
            loop {
                let attesa = if !nessuna_sessione_attiva() {
                    log::info!("[aggiornamento] sessione in corso, riprovo tra poco");
                    MIN_INTERVAL
                } else {
                    match controlla_e_aggiorna() {
                        Ok(true) => RETRY_INTERVAL,
                        Ok(false) => DUR_ONE_DAY,
                        Err(e) => {
                            log::error!("[aggiornamento] non riuscito: {e}");
                            RETRY_INTERVAL
                        }
                    }
                };
                std::thread::sleep(attesa);
            }
        });
    if let Err(e) = avvio {
        log::error!("[aggiornamento] impossibile avviare il controllo: {e}");
    }
}

/// Formato del pacchetto FortLink installato: "deb", "rpm", "rpm-suse" (None = AppImage o altro).
fn formato_pacchetto() -> Option<&'static str> {
    let ok = |cmd: &str, args: &[&str]| -> Option<String> {
        let out = Command::new(cmd).args(args).output().ok()?;
        out.status
            .success()
            .then(|| String::from_utf8_lossy(&out.stdout).to_string())
    };
    if ok("dpkg-query", &["-W", "-f=${Status}", PACCHETTO])
        .is_some_and(|s| s.contains("install ok installed"))
    {
        return Some("deb");
    }
    if ok("rpm", &["-q", PACCHETTO]).is_some() {
        let os = std::fs::read_to_string("/etc/os-release").unwrap_or_default().to_lowercase();
        let suse = os
            .lines()
            .any(|l| (l.starts_with("id=") || l.starts_with("id_like=")) && l.contains("suse"));
        return Some(if suse { "rpm-suse" } else { "rpm" });
    }
    None
}

/// true se ha avviato un'installazione.
fn controlla_e_aggiorna() -> ResultType<bool> {
    if !config::Config::get_bool_option(keys::OPTION_ALLOW_AUTO_UPDATE) {
        log::info!("[aggiornamento] disattivato nelle impostazioni");
        return Ok(false);
    }
    let Some(formato) = formato_pacchetto() else {
        log::info!("[aggiornamento] FortLink non installato come pacchetto deb/rpm: niente aggiornamento automatico");
        return Ok(false);
    };
    crate::common::fortlink_check_update()?;
    let url = crate::common::SOFTWARE_UPDATE_URL.lock().unwrap().clone();
    if url.is_empty() {
        log::info!("[aggiornamento] nessuna versione nuova");
        return Ok(false);
    }
    let query = crate::update_metadata::UpdateArtifactQuery {
        platform: "linux",
        arch: std::env::consts::ARCH,
        format: formato,
    };
    let artifact = verified_update_artifact_from_release_page_url(&url, &query)?;
    let Some(nome) = get_update_download_file_from_url(&artifact.url)
        .and_then(|p| p.file_name().map(|n| n.to_owned()))
    else {
        bail!("indirizzo del pacchetto non accettato: {}", artifact.url);
    };
    let cartella = cartella_privata()?;
    let file = cartella.join(nome);
    log::info!("[aggiornamento] scarico {} ({formato}, {})", artifact.url, artifact.version);
    ensure_verified_update_artifact(&artifact.url, &file, artifact.size, &artifact.sha256)?;
    if !nessuna_sessione_attiva() {
        log::info!("[aggiornamento] e' iniziata una sessione, installo piu' tardi");
        return Ok(false);
    }
    installa(formato, &file)?;
    Ok(true)
}

/// Cartella di root, 0700, non un collegamento: un utente locale non puo' sostituire il pacchetto.
fn cartella_privata() -> ResultType<PathBuf> {
    let p = PathBuf::from(CARTELLA);
    match std::fs::symlink_metadata(&p) {
        Ok(m) => {
            if !m.file_type().is_dir() || m.uid() != 0 {
                bail!("{CARTELLA} non e' una cartella di root");
            }
        }
        Err(_) => std::fs::create_dir_all(&p)?,
    }
    std::fs::set_permissions(&p, std::fs::Permissions::from_mode(0o700))?;
    // pacchetti delle volte precedenti
    if let Ok(voci) = std::fs::read_dir(&p) {
        for v in voci.flatten() {
            let vecchio = v
                .metadata()
                .ok()
                .and_then(|m| m.modified().ok())
                .and_then(|t| t.elapsed().ok())
                .is_some_and(|d| d > DUR_ONE_DAY * 3);
            if vecchio {
                let _ = std::fs::remove_file(v.path());
            }
        }
    }
    Ok(p)
}

fn installa(formato: &str, file: &Path) -> ResultType<()> {
    let Some(f) = file.to_str() else {
        bail!("percorso non valido");
    };
    let esiste = |c: &str| {
        ["/usr/bin", "/usr/sbin", "/bin", "/sbin"]
            .iter()
            .any(|d| Path::new(d).join(c).exists())
    };
    let comando: Vec<&str> = match formato {
        "deb" => vec![
            "apt-get",
            "install",
            "-y",
            "-o",
            "Dpkg::Options::=--force-confold",
            f,
        ],
        "rpm-suse" => vec!["zypper", "--non-interactive", "install", "--allow-unsigned-rpm", f],
        _ if esiste("dnf") => vec!["dnf", "install", "-y", f],
        _ => vec!["yum", "install", "-y", f],
    };
    let unita = format!("fortlink-aggiornamento-{}", chrono::Local::now().format("%Y%m%d%H%M%S"));
    log::info!("[aggiornamento] installo con {} (unita' {unita})", comando[0]);
    let out = Command::new("systemd-run")
        .args([
            "--unit",
            unita.as_str(),
            "--collect",
            "--setenv=DEBIAN_FRONTEND=noninteractive",
        ])
        .args(&comando)
        .output()?;
    if !out.status.success() {
        bail!(
            "systemd-run non riuscito: {}",
            String::from_utf8_lossy(&out.stderr).trim()
        );
    }
    Ok(())
}

/// Chiede ai processi --server degli utenti (IPC) se ci sono connessioni attive.
fn nessuna_sessione_attiva() -> bool {
    let uids = uid_dei_server();
    let rt = match hbb_common::tokio::runtime::Runtime::new() {
        Ok(rt) => rt,
        Err(e) => {
            log::warn!("[aggiornamento] stato delle sessioni non leggibile: {e}");
            return false;
        }
    };
    rt.block_on(async {
        for uid in uids {
            // nessun canale IPC: processo appena avviato o in chiusura, senza sessioni
            let Ok(mut conn) = crate::ipc::connect_for_uid(1_000, uid, "").await else {
                continue;
            };
            if conn
                .send(&crate::ipc::Data::HasNoActiveConns(None))
                .await
                .is_err()
            {
                return false;
            }
            match conn.next_timeout(1_000).await {
                Ok(Some(crate::ipc::Data::HasNoActiveConns(Some(true)))) => {}
                _ => return false,
            }
        }
        true
    })
}

/// uid dei processi "<app> --server" in esecuzione.
fn uid_dei_server() -> Vec<u32> {
    let app = crate::get_app_name().to_lowercase();
    let mut uids = Vec::new();
    let Ok(proc_) = std::fs::read_dir("/proc") else {
        return uids;
    };
    for e in proc_.flatten() {
        let Ok(cmd) = std::fs::read(e.path().join("cmdline")) else {
            continue;
        };
        let parti: Vec<String> = cmd
            .split(|b| *b == 0)
            .map(|p| String::from_utf8_lossy(p).to_string())
            .collect();
        let nostro = parti.first().is_some_and(|p| {
            Path::new(p)
                .file_name()
                .is_some_and(|n| n.to_string_lossy().to_lowercase() == app)
        });
        if nostro && parti.iter().any(|p| p == "--server") {
            if let Ok(m) = std::fs::metadata(e.path()) {
                if !uids.contains(&m.uid()) {
                    uids.push(m.uid());
                }
            }
        }
    }
    uids
}
