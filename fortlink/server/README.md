# Server FortLink (hbbs)

Il server ID di FortLink è [RustDesk Server](https://github.com/rustdesk/rustdesk-server) **1.1.16** (AGPL-3.0)
con la patch `fortlink-hbbs-tcp-register.patch`. Il relay (hbbr) è quello ufficiale, senza modifiche.

## Cosa aggiunge la patch
- **Registrazione dei PC via TCP e WebSocket** (la versione open source la accetta solo via UDP):
  i PC dietro firewall che bloccano l'UDP restano online sulla connessione `wss://…/ws/id`
  o TCP 21116; le richieste di connessione arrivano su quella connessione; heartbeat ogni 15 s.
- **Scambio di chiavi sulla TCP 21116** (schema v0 del client RustDesk): necessario ai client
  con utente loggato, che altrimenti falliscono con `Failed to secure tcp: deadline has elapsed`.
  Il server lo propone ai client che restano in silenzio per 1 s; poi il canale è cifrato (secretbox).
- **Stato online via WebSocket**: risponde a `OnlineRequest` anche su `/ws/id` (i client con WebSocket
  non usano la porta 21115), così la rubrica mostra correttamente i PC online.
- Con WebSocket dietro proxy: IP reale da `X-Real-IP`, mantenendo la porta sorgente.

## Correzioni di sicurezza aggiunte in fl4 (01/01/2027)
Riprese da rustdesk-server successivo alla 1.1.16:
- **Permessi imposti da chi si collega** (`a04cdde`, #756): `RequestRelay` viene inoltrata senza
  permessi, contesto di audit e token. Il protocollo della 1.1.16 non conosce quei campi (9 e 10) e
  li inoltrava come campi sconosciuti: qui vengono tolti per numero, a differenza di upstream.
- Riflessione UDP con `PunchHoleSent` e `LocalAddr` (`109d9a2`).
- ID al massimo di 253 byte e registro delle richieste limitato (`5e37f45`, #713).
- UUID del relay validato (`44de977`), protobuf 3.7.2 (`0d915e6`, #684), tempo massimo di apertura
  WebSocket (`474fbc7`, #722).

Prova: `prova-hbbs.py` (istruzioni nel file).

## Ricostruire il binario
```bash
git clone --branch 1.1.16 --recurse-submodules https://github.com/rustdesk/rustdesk-server.git
cd rustdesk-server && git apply ../fortlink-hbbs-tcp-register.patch
rustup target add x86_64-unknown-linux-musl
CC_x86_64_unknown_linux_musl=musl-gcc cargo build --release --target x86_64-unknown-linux-musl --bin hbbs
cp target/x86_64-unknown-linux-musl/release/hbbs <cartella con Dockerfile>/hbbs
```

## Installazione sulla VPS
Cartella `/opt/fortlink-server/hbbs-fortlink/` con `hbbs`, `Dockerfile`, `installa.sh`, `ripristina.sh`
e `SHA256SUMS` (`sha256sum hbbs Dockerfile installa.sh > SHA256SUMS`), poi `bash installa.sh`.
Ritorno all'hbbs ufficiale: `bash ripristina.sh <backup docker-compose.yml>`.
