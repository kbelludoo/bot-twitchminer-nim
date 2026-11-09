# ⚡ Twitch Miner — Native Nim Engine (ARC/ORC)

Autonomous channel points miner and stream watcher for **Twitch.tv** rewritten in native **Nim 2.2** with zero-overhead memory management (`--mm:orc`), asynchronous GraphQL client, and complete parity with Go and Rust implementations.

---

## 🚀 Características & Paridade 100%

- **Twitch GQL Integration**: Autenticação e sincronização via GraphQL oficial (`https://gql.twitch.tv/gql`, Client ID `kimne78kx3ncx6brgo4mv6wki5h1ko`).
- **Detecção & Gestão de Slots de Transmissão**: Alocação dinâmica de canais ao vivo até `maxConcurrent` streams simultâneas.
- **Auto-Claim de Pontos & Bônus**: Rastreamento de pontos e bônus comunitários por streamer.
- **Dashboard Web & Prometheus Metrics (Porta 3010)**: Telemetria em tempo real em `/api/status`, métricas Prometheus em `/metrics`, e interface HTML em `/`.
- **Baixo Consumo de Recursos**: < 8 MB de RAM utilizando o modelo determinístico ARC/ORC do Nim.

---

## 🛠️ Compilação Cruzada (Cross-Compilation via Zig)

```bash
nim c --os:linux --cpu:amd64 --gcc.exe:zigcc-linux-gnu.bat --gcc.linkerexe:zigcc-linux-gnu.bat -d:ssl -d:release -o:twitch-miner-linux-nim main.nim
```

---

## ⚙️ Configuração

Copie o arquivo `config.example.json` para `config.json` e configure seu auth token e streamers:

```bash
cp config.example.json config.json
```
