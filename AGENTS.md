# Regras de trabalho para o Codex

## Antes de editar

- Responde em português europeu, salvo indicação em contrário. Mantém o idioma e as convenções do código, da documentação e da interface do projeto.
- Confirma o ramo de base e o estado local com `git status --short --branch`. Preserva o trabalho em curso. Consulta as instruções da pasta, o guia do projeto e a parte relevante da integração contínua (CI).
- Define o resultado observável e o comando que o comprova. Para um erro, começa por reproduzi-lo e deixa um teste de regressão sempre que possível.
- Localiza os pontos de entrada, os consumidores e os testes com pesquisas específicas. Usa o mapa do projeto quando existir. Evita ler árvores inteiras, binários, ficheiros gerados e registos extensos.

## Ao implementar

- Faz a alteração mais pequena que resolva o pedido completo. Inclui os testes, a migração de dados e a documentação que o comportamento exigir. Separa limpezas sem relação com o pedido.
- Reutiliza primeiro os padrões do projeto, a biblioteca padrão e as dependências instaladas. Para uma dependência nova, verifica a licença, o impacto no tamanho e o ficheiro de versões.
- Altera a fonte dos dados gerados e executa o gerador previsto. Preserva as referências congeladas, o formato dos dados guardados e a compatibilidade das interfaces.
- Mantém segredos, chaves de assinatura, dados pessoais e registos de sessões fora dos commits e dos relatórios.

## Ao verificar e entregar

- Durante a edição, começa pelo teste mais próximo da alteração. Antes da entrega, executa as verificações exigidas pelo projeto. Respeita as instruções específicas do diretório e confirma os comandos na versão atual do código.
- Para otimizar, define primeiro a métrica, a carga e o critério de aceitação. Compara a mesma entrada nas duas revisões, no mesmo ambiente. Confirma que o resultado funcional se mantém e comunica a variação entre repetições.
- Mantém o código de saída real de cada comando. Distingue sucesso, falha, teste omitido e verificação pendente. Mostra apenas o excerto útil de uma falha.
- Revê o diff, incluindo ficheiros novos. Se for pedido um ramo, usa `codex/<tema>` salvo convenção local. Deixa a integração para quem mantém o projeto, salvo instrução explícita e compatível com as regras do projeto.
- Conclui com o que mudou, os comandos executados e respetivos resultados, e o que ficou por validar.

## enterprise-sim2 · Godot e simulação por passos

Lê `docs/progress.md`, `docs/decisions/`, `docs/sources.md` e `scripts/pins.env`. Distingue a fase implementada das funcionalidades previstas. Mantém os dados em `ships/`, a apresentação em `ui/` e o motor em `sim/`. Regista a origem de cada parâmetro novo.

### Verificação

- Em Bash, começa por `scripts/check_sim_purity.sh`, `python3 -I scripts/check_ship_sources.py` e `scripts/selftest_checks.sh`.
- Com Godot e GdUnit4 nas versões do projeto, executa `scripts/run_tests.sh` sem interface gráfica. Consulta os relatórios em `build/reports/`.
- Se a alteração afetar a distribuição, valida o destino correspondente com `scripts/export.sh linux debug`, `scripts/export.sh windows debug` ou `scripts/export.sh android debug`. Usa `scripts/print_sizes.sh build/linux` ou a pasta equivalente do destino escolhido.

### Otimização

Em `sim/core/sim.gd`, repete a mesma sequência de comandos com a mesma semente e verifica a ordem dos eventos e o estado a cada passo. Mede `step()` e `snapshot()` em separado. Se as cópias profundas pesarem, testa primeiro que alterar um comando depois de `submit()` ou uma cópia devolvida por `snapshot()` nunca muda o estado interno. Mantém relógio real, cenas e aleatoriedade global fora do motor.
