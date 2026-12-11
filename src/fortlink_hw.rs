// FortLink: codifica video hardware protetta (11/12/2026).
//
// Su alcune schede grafiche (Intel vecchie con driver VA "i965", es. Sandy Bridge) la codifica
// hardware blocca l'intero PC appena inizia una sessione. Qui:
//  1. elenco delle schede a rischio (Linux, ID PCI Intel precedenti a Broadwell): codifica
//     hardware disattivata prima della prima connessione;
//  2. rete di sicurezza (Linux): un segnale su disco con il boot_id viene scritto quando parte un
//     codificatore hardware e tolto quando si ferma. Se dopo un riavvio il segnale c'e' ancora
//     con un boot_id diverso, il PC si e' bloccato (o spento) durante una sessione: la codifica
//     hardware viene disattivata e annotata come "blocco";
//  3. comando dal portale (via server API, risposta all'heartbeat): "Y" forza attiva, "N" forza
//     disattiva, "" automatico. La scelta manuale vince sempre su quella automatica;
//  4. stato riportato al server API in ogni heartbeat (fortlink_hwcodec).
//
// Opzioni (sincronizzate tra servizio e processi utente come le altre):
//  enable-hwcodec            opzione standard di RustDesk ("N" = disattivata)
//  fortlink-hwcodec-forzato  "Y" / "N" / "" dal portale
//  fortlink-hwcodec-blocco   data del blocco rilevato ("" = nessuno)
//  fortlink-hwcodec-da-noi   "Y" se "enable-hwcodec=N" l'abbiamo messo noi (per poterlo togliere)

use hbb_common::{config::Config, log};

const OPT_HW: &str = "enable-hwcodec";
const OPT_FORZATO: &str = "fortlink-hwcodec-forzato";
const OPT_BLOCCO: &str = "fortlink-hwcodec-blocco";
const OPT_DA_NOI: &str = "fortlink-hwcodec-da-noi";

fn imposta(chiave: &str, valore: &str) {
    if Config::get_option(chiave) != valore {
        Config::set_option(chiave.to_owned(), valore.to_owned());
    }
}

/// Scheda grafica a rischio (solo Linux): descrizione "vendor:device" se a rischio.
#[cfg(target_os = "linux")]
fn gpu_a_rischio() -> Option<String> {
    for (vendor, device) in gpu_pci() {
        if vendor == 0x8086 && intel_vecchia(device) {
            return Some(format!("Intel {:04x}:{:04x} (pre-Broadwell, driver i965)", vendor, device));
        }
    }
    None
}

#[cfg(not(target_os = "linux"))]
fn gpu_a_rischio() -> Option<String> {
    None
}

/// Intel precedenti a Broadwell (gen 8): Ironlake, Sandy Bridge, Ivy Bridge, Haswell, Bay Trail
/// (ID < 0x1600) e le vecchie GMA/GMA HD (0x25xx-0x2Fxx, 0x35xx, Pineview 0xA0xx).
/// Usano il driver VA "i965", con cui la codifica H.264 puo' bloccare la GPU.
#[cfg(any(target_os = "linux", test))]
fn intel_vecchia(device: u32) -> bool {
    device < 0x1600 || (0x2500..=0x2FFF).contains(&device) || (0x3500..=0x35FF).contains(&device)
        || (0xA000..=0xA0FF).contains(&device)
}

#[cfg(target_os = "linux")]
fn gpu_pci() -> Vec<(u32, u32)> {
    let mut v = Vec::new();
    let Ok(dir) = std::fs::read_dir("/sys/class/drm") else {
        return v;
    };
    for e in dir.flatten() {
        let nome = e.file_name().to_string_lossy().to_string();
        // solo le schede (card0, card1...), non i connettori (card0-HDMI-A-1) ne' renderD*
        if !nome.starts_with("card") || nome.contains('-') {
            continue;
        }
        let leggi = |f: &str| -> Option<u32> {
            let s = std::fs::read_to_string(e.path().join("device").join(f)).ok()?;
            u32::from_str_radix(s.trim().trim_start_matches("0x"), 16).ok()
        };
        if let (Some(vendor), Some(device)) = (leggi("vendor"), leggi("device")) {
            if !v.contains(&(vendor, device)) {
                v.push((vendor, device));
            }
        }
    }
    v
}

#[cfg(target_os = "linux")]
fn descrizione_gpu() -> String {
    gpu_pci()
        .iter()
        .map(|(v, d)| format!("{:04x}:{:04x}", v, d))
        .collect::<Vec<_>>()
        .join(", ")
}

#[cfg(not(target_os = "linux"))]
fn descrizione_gpu() -> String {
    String::new()
}

// ------------------------------------------------------------------ rete di sicurezza (Linux)
#[cfg(target_os = "linux")]
fn file_segnale() -> std::path::PathBuf {
    Config::path("fortlink-hwcodec-sessione")
}

#[cfg(target_os = "linux")]
fn boot_id() -> String {
    std::fs::read_to_string("/proc/sys/kernel/random/boot_id")
        .unwrap_or_default()
        .trim()
        .to_owned()
}

/// Se c'e' un segnale di sessione hardware rimasto da un avvio precedente, il PC si e' fermato
/// durante una sessione con la codifica hardware: lo annota come blocco.
#[cfg(target_os = "linux")]
fn controlla_segnale() {
    let p = file_segnale();
    let Ok(contenuto) = std::fs::read_to_string(&p) else {
        return;
    };
    let rimasto = contenuto.trim();
    if !rimasto.is_empty() && rimasto != boot_id() {
        let quando = chrono::Local::now().format("%Y-%m-%d %H:%M").to_string();
        log::warn!(
            "FortLink: il PC si e' fermato durante una sessione con codifica hardware: la disattivo ({quando})"
        );
        imposta(OPT_BLOCCO, &quando);
    }
    if rimasto != boot_id() {
        let _ = std::fs::remove_file(&p);
    }
}

#[cfg(target_os = "linux")]
static SESSIONI_HW: std::sync::atomic::AtomicUsize = std::sync::atomic::AtomicUsize::new(0);

/// Da tenere in vita per tutta la durata di un codificatore video (video_service).
pub struct SessioneHw {
    #[allow(dead_code)]
    attiva: bool,
}

impl SessioneHw {
    pub fn avvia(hardware: bool) -> Self {
        #[cfg(target_os = "linux")]
        if hardware {
            use std::io::Write;
            if SESSIONI_HW.fetch_add(1, std::sync::atomic::Ordering::SeqCst) == 0 {
                let p = file_segnale();
                if let Ok(mut f) = std::fs::File::create(&p) {
                    // scritto e sincronizzato subito: un blocco del PC arriva pochi secondi dopo
                    let _ = f.write_all(boot_id().as_bytes());
                    let _ = f.sync_all();
                    if let Some(dir) = p.parent() {
                        if let Ok(d) = std::fs::File::open(dir) {
                            let _ = d.sync_all();
                        }
                    }
                }
            }
            return Self { attiva: true };
        }
        let _ = hardware;
        Self { attiva: false }
    }
}

impl Drop for SessioneHw {
    fn drop(&mut self) {
        #[cfg(target_os = "linux")]
        if self.attiva
            && SESSIONI_HW.fetch_sub(1, std::sync::atomic::Ordering::SeqCst) == 1
        {
            let _ = std::fs::remove_file(file_segnale());
        }
    }
}

// ------------------------------------------------------------------ decisione
/// Motivo della disattivazione automatica ("" = nessuno).
fn motivo_automatico() -> String {
    let blocco = Config::get_option(OPT_BLOCCO);
    if !blocco.is_empty() {
        return format!("blocco rilevato il {blocco}");
    }
    gpu_a_rischio().map(|g| format!("scheda a rischio: {g}")).unwrap_or_default()
}

/// Applica la scelta (manuale o automatica) all'opzione enable-hwcodec.
pub fn applica() {
    #[cfg(target_os = "linux")]
    controlla_segnale();
    let forzato = Config::get_option(OPT_FORZATO);
    let da_noi = Config::get_option(OPT_DA_NOI) == "Y";
    let spegni = match forzato.as_str() {
        "Y" => false,
        "N" => true,
        _ => !motivo_automatico().is_empty(),
    };
    if spegni {
        if Config::get_option(OPT_HW) != "N" {
            log::info!("FortLink: codifica hardware disattivata ({})", stato_motivo());
            imposta(OPT_HW, "N");
            imposta(OPT_DA_NOI, "Y");
        }
    } else if forzato == "Y" {
        imposta(OPT_HW, "");
        imposta(OPT_DA_NOI, "");
    } else if da_noi {
        // automatico e nessun rischio: togliamo solo il "N" messo da noi, non quello dell'utente
        imposta(OPT_HW, "");
        imposta(OPT_DA_NOI, "");
    }
}

fn stato_motivo() -> String {
    match Config::get_option(OPT_FORZATO).as_str() {
        "Y" => "forzata attiva dal portale".to_owned(),
        "N" => "forzata disattiva dal portale".to_owned(),
        _ => {
            let m = motivo_automatico();
            if m.is_empty() {
                if Config::get_option(OPT_HW) == "N" {
                    "disattivata nelle impostazioni del PC".to_owned()
                } else {
                    String::new()
                }
            } else {
                m
            }
        }
    }
}

/// Comando dal portale (risposta all'heartbeat): "Y", "N" oppure "" (automatico).
pub fn comando(valore: &str) {
    let v = match valore {
        "Y" | "N" => valore,
        _ => "",
    };
    if Config::get_option(OPT_FORZATO) == v {
        return;
    }
    log::info!("FortLink: codifica hardware dal portale: {}", if v.is_empty() { "automatico" } else { v });
    imposta(OPT_FORZATO, v);
    if v == "Y" {
        // il tecnico dice che su questo PC funziona: il blocco annotato non vale piu'
        imposta(OPT_BLOCCO, "");
    }
    applica();
}

/// Stato per il server API (heartbeat).
pub fn stato() -> serde_json::Value {
    let forzato = Config::get_option(OPT_FORZATO);
    serde_json::json!({
        "attiva": Config::get_option(OPT_HW) != "N",
        "forzato": forzato,
        "motivo": stato_motivo(),
        "gpu": descrizione_gpu(),
    })
}

#[cfg(test)]
mod tests {
    use super::intel_vecchia;

    #[test]
    fn elenco_intel() {
        assert!(intel_vecchia(0x0102)); // Sandy Bridge (HP 8200 Elite)
        assert!(intel_vecchia(0x0166)); // Ivy Bridge
        assert!(intel_vecchia(0x0416)); // Haswell
        assert!(intel_vecchia(0x0F31)); // Bay Trail
        assert!(intel_vecchia(0x2A42)); // GM45
        assert!(!intel_vecchia(0x1616)); // Broadwell
        assert!(!intel_vecchia(0x5916)); // Kaby Lake
        assert!(!intel_vecchia(0x3E92)); // Coffee Lake
        assert!(!intel_vecchia(0x9A49)); // Tiger Lake
        assert!(!intel_vecchia(0x4680)); // Alder Lake
        assert!(!intel_vecchia(0x22B0)); // Cherry View (gen 8)
    }
}
