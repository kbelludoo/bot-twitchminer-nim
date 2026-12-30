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

## Mini IA especialista neste programa

Este programa tem uma mini IA dentro dele (`mini_ia.nim`), especialista somente nele: nao conversa, nao sabe do mundo e nao muda nenhuma regra do programa. Ela le medidas internas e ajusta o intervalo de checagem dos canais (a partir do valor configurado), dentro do limite 30..300 segundos (padrao 60 sem dados, comportamento atual preservado). Pesos ternarios -1/0/+1 (1,58 bit, empacotados 5 por byte), inferencia por soma/subtracao e aprendizado com o resultado do ajuste (`registrarResultado`). Teste: `nim c --mm:orc -d:release -r testar_mini_ia.nim`.

**Log da mini IA:** cada aprendizado anexa uma linha legível em
`mini_ia.log` (caminho parametrizável em `novaMiniIa*(caminhoLog)`):
`ts=<epoch> entradas=<csv> ajuste=<saida> resultado=bom|ruim pesos=<hex ternário>`.
Ao abrir, a mini IA relê o log e retoma os pesos da última linha
válida, sem perder o que coletou; apagar o arquivo zera o aprendizado.

**Aprendizado no loop:** em `manager.nim` a instancia e persistente e o sinal e real: ciclo de checagens GQL com mais respostas ok do que erros = `bom`, empate/maioria de erro = `ruim` (ciclo sem checagem nao registra), com medidas reais (erros/ok recentes com decaimento, latencia GQL media do ciclo, canais ao vivo); sem dados o intervalo segue o configurado.
