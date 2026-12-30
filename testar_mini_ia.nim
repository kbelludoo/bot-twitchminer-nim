## Teste da mini IA do bot-twitchminer-nim: empacotamento ternario,
## limite do ajuste e aprendizado mudando a saida.
import std/[os, strutils]
import std/unittest
import mini_ia

suite "mini IA bot-twitchminer-nim":
  test "empacotamento ternario 5 por byte sem erro":
    var pesos: seq[int]
    for i in 0 ..< 20: pesos.add((i mod 3) - 1)
    let bytes = empacotarTernario(pesos)
    check bytes.len == 4
    check desempacotarTernario(bytes, 20) == pesos

  test "sem dados devolve a base e extremo respeita o limite":
    let ia = novaMiniIaTwitchMiner("")
    check ia.intervaloChecagemCanaisSeg(MedidasTwitchMiner()) == AjusteBase
    var m = MedidasTwitchMiner()
    m.errosGql = 1000.0
    let ajuste = ia.intervaloChecagemCanaisSeg(m)
    check ajuste >= AjusteMinimo and ajuste <= AjusteMaximo

  test "aprendizado muda a saida":
    var ia = novaMiniIaTwitchMiner("")
    var m = MedidasTwitchMiner()
    m.errosGql = 5.0
    let antes = ia.intervaloChecagemCanaisSeg(m)
    for _ in 1 .. 30:
      ia.registrarResultado(m, funcionou = false)
    let depois = ia.intervaloChecagemCanaisSeg(m)
    echo "  ajuste antes=", antes, " depois de aprender=", depois,
         " pesos=", ia.pesos, " empacotados=", ia.pesosEmpacotados().len, " byte(s)"
    check depois != antes

suite "log persistente mini IA bot-twitchminer-nim":
  test "aprender grava log legivel e nova instancia retoma":
    let caminho = getTempDir() / "mini_ia_log_teste_bot-twitchminer-nim.log"
    removeFile(caminho)
    var m = MedidasTwitchMiner()
    m.latenciaGqlMs = 1000.0
    var ia = novaMiniIaTwitchMiner(caminho)
    for _ in 1 .. 30:
      ia.registrarResultado(m, funcionou = false)
    check fileExists(caminho)
    let conteudo = readFile(caminho)
    check "ts=" in conteudo
    check "entradas=" in conteudo
    check "ajuste=" in conteudo
    check "resultado=ruim" in conteudo
    check "pesos=" in conteudo
    var ia2 = novaMiniIaTwitchMiner(caminho)
    check ia2.pesos == ia.pesos
    check ia2.intervaloChecagemCanaisSeg(m) == ia.intervaloChecagemCanaisSeg(m)
    echo "  log: ", conteudo.splitLines()[^2]
    removeFile(caminho)

  test "log ausente ou corrompido nao quebra":
    let caminho = getTempDir() / "mini_ia_log_teste_bot-twitchminer-nim.log"
    removeFile(caminho)
    check novaMiniIaTwitchMiner(caminho).pesos == novaMiniIaTwitchMiner("").pesos
    writeFile(caminho, "lixo sem pesos\npesos=zz\npesos=\n")
    check novaMiniIaTwitchMiner(caminho).pesos == novaMiniIaTwitchMiner("").pesos
    removeFile(caminho)

import manager

suite "aprendizado no loop bot-twitchminer-nim":
  test "sinal do ciclo: mais ok que erros bom, resto ruim":
    check cicloChecagemFuncionou(3, 1)
    check cicloChecagemFuncionou(1, 0)
    check not cicloChecagemFuncionou(1, 1)
    check not cicloChecagemFuncionou(0, 2)
    check not cicloChecagemFuncionou(0, 0)

  test "ciclos GQL com erro gravam log, retomam e mudam o intervalo":
    let caminho = getTempDir() / "mini_ia_loop_teste_bot-twitchminer-nim.log"
    removeFile(caminho)
    var ia = novaMiniIaTwitchMiner(caminho)
    # Sem dados: intervalo configurado preservado.
    check ia.intervaloChecagemCanaisSeg(MedidasTwitchMiner(), base = 60) == 60
    check ia.intervaloChecagemCanaisSeg(MedidasTwitchMiner(), base = 120) == 120
    # Mesmo fluxo de manager.nim: intervalo com medidas reais, depois
    # registrarResultado(pendente, cicloChecagemFuncionou(ok, erros)).
    var erros = 0.0
    var ok = 0.0
    var pendente = false
    var medidasPendentes = MedidasTwitchMiner()
    var intervaloAntes = 0
    for i in 1 .. 30:
      let (cicloOk, cicloErros) = (0, 4)  # GQL falhando todo ciclo
      if pendente:
        ia.registrarResultado(medidasPendentes,
                              cicloChecagemFuncionou(cicloOk, cicloErros))
      erros = erros * 0.8 + cicloErros.float
      ok = ok * 0.8 + cicloOk.float
      let m = medidasChecagem(erros, 1800.0, 2.0, ok)
      if i == 2:
        intervaloAntes = ia.intervaloChecagemCanaisSeg(m, base = 60)
      medidasPendentes = m
      pendente = true
    let intervaloDepois = ia.intervaloChecagemCanaisSeg(medidasPendentes,
                                                        base = 60)
    check fileExists(caminho)
    let conteudo = readFile(caminho)
    check conteudo.count("resultado=ruim") == 29  # 1o ciclo sem pendente
    echo "  loop: intervalo ciclo2=", intervaloAntes,
         "s apos 29 ciclos ruins=", intervaloDepois,
         "s errosRecentes=", erros, " pesos=", ia.pesos
    check intervaloDepois != intervaloAntes
    check intervaloDepois >= AjusteMinimo and intervaloDepois <= AjusteMaximo
    var ia2 = novaMiniIaTwitchMiner(caminho)
    check ia2.pesos == ia.pesos
    removeFile(caminho)
    var iaSemLog = novaMiniIaTwitchMiner(
      getTempDir() / "pasta_que_nao_existe_xyz" / "mini_ia.log")
    iaSemLog.registrarResultado(medidasChecagem(5.0, 0.0, 0.0, 0.0), false)
    check iaSemLog.intervaloChecagemCanaisSeg(MedidasTwitchMiner(),
                                              base = 60) == 60
