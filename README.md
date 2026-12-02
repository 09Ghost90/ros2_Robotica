# Braço plotter: SCARA 2R + ESP32 + ROS 2

O robô desenha numa folha A3. O software de desenho gera um CSV, o ROS 2 leva os pontos até o
ESP32 e o ESP32 faz a cinemática inversa, o PID dos motores e leitura dos sensores e atuação da caneta.

```
software de desenho ──TCP──> [ponte_drawing] ══ ROS 2 ══> [ponte_esp] ──TCP──> ESP32
  (enviar_csv.py)            /plotter/para_esp            /plotter/do_esp      (firmware do Felipe)
                                                │
                                                └──> [replay_logs] ──/joint_states──> RViz (opcional)
```

O ESP32 e o software de desenho continuam falando TCP, exatamente como antes. Nenhum dos dois sabe
que o ROS 2 está no meio: o desenho conecta na ponte como se fosse o ESP32, e a ponte conecta no
ESP32 como se fosse o desenho.

## Estrutura

| Pasta | O que tem |
|---|---|
| `ros2_ws/src/plotter_ponte` | **Pacote ROS 2** (Python): as duas pontes, o replay dos logs, ESP32 falso, cliente de teste, launch, URDF do braço |
| `Dockerfile`, `docker/` | Imagem Docker com o pacote pronto para rodar |
| `desenho/desenho_coordenadas.html` + `servidor.py` | Software de desenho: desenha na A3 e grava `desenho/coordenadas.csv` |
| `desenho/enviar_csv.py` | Manda um CSV para o robô (pela ponte ou direto no ESP32) e salva os logs do desenho |
| `simulacao/plotter_interativo.m` | Simulação MATLAB: cinemática, trajetória, motores, encoder, servo |
| `firmware/` | Testes de hardware do ESP32 (o firmware do robô é o do Felipe, `fw-scara-arm-felipe`) |
| `microros_ws/`, `guardado/` | Plano antigo (micro-ROS no ESP32), guardado. Não é usado pela ponte |

## Os nós ROS 2 (`plotter_ponte`)

| Nó | O que faz |
|---|---|
| `ponte_drawing` | Servidor TCP na porta **13415** (finge ser o ESP32). O que o desenho manda vai para `/plotter/para_esp`; o que chega em `/plotter/do_esp` volta para o desenho |
| `ponte_esp` | Cliente TCP do ESP32 (parâmetros `ip_esp`, `porta_esp`). Repassa `/plotter/para_esp` para o ESP32 e publica as respostas em `/plotter/do_esp` |
| `replay_logs` | Opcional. Pega os logs que o ESP32 manda no fim do desenho e publica em `/joint_states`, no tempo certo, para o RViz mostrar o movimento |

Os tópicos são `std_msgs/UInt8MultiArray` (bytes) com QoS *reliable* + *keep all*. As pontes não
interpretam o protocolo, só passam os bytes na ordem.

Ferramentas de teste (não são nós ROS): `esp_falso` imita o ESP32 na porta 13416 e `cliente_teste`
manda um quadrado de 7 pontos.

---

## Docker (jeito recomendado)

Funciona em **Linux** com Docker. As pontes e o ESP32 precisam estar na mesma rede.

### 1. Gerar a imagem (uma vez)

```bash
git clone https://github.com/09Ghost90/ros2_Robotica.git plotter_ws
cd plotter_ws
docker build -t plotter_ponte .
```

### 2. Rodar a ponte

```bash
docker run --rm -it --net=host --ipc=host -e IP_ESP=192.168.0.6 plotter_ponte
```

- `IP_ESP` é o IP que o ESP32 mostra no monitor serial ao ligar (`ESP32 IP: ...`).
- `--net=host` deixa a porta 13415 do container visível na rede do PC, e o container alcança o ESP32.
  No Docker Desktop (Windows/Mac), troque por `-p 13415:13415`.
- A ponte só conecta no ESP32 quando chega o primeiro comando do desenho.
- `--ipc=host` faz os containers (ponte e replay) conseguirem trocar mensagens ROS entre si pela
  memória compartilhada. Sem ele, um container vê os tópicos do outro, mas as mensagens não chegam.

Deixe esse terminal aberto. Os logs mostram `drawing conectou` e `conectado ao ESP32 ...`.

### 3. Enviar o desenho (quem está com o CSV)

Em qualquer computador da mesma rede, só com Python 3 (não precisa de ROS nem Docker):

```bash
python3 desenho/enviar_csv.py IP_DO_PC_DA_PONTE                  # manda desenho/coordenadas.csv
python3 desenho/enviar_csv.py IP_DO_PC_DA_PONTE meu_desenho.csv
```

Se for no mesmo PC da ponte, o IP é `127.0.0.1`. O script:
1. lê o CSV e mostra quantos pontos e a faixa de x e y;
2. manda o desenho (`RECEIVE_DRAWING`) e espera o ESP32 confirmar;
3. manda desenhar (`DRAW`), espera o fim e salva os logs em `desenho/logs_AAAAMMDD_HHMMSS.csv`;
4. encerra (`END`).

CSV aceitos (pela primeira linha):
- o do software de desenho: `traco,x_mm,y_mm,caneta,x_robo_mm,y_robo_mm`. Usa `x_robo_mm` e
  `y_robo_mm` (medidos do eixo do ombro), convertidos para cm.
- `pen,x,y` em cm, o formato do `server.py` do Felipe.

Caneta: `1` = abaixada (riscando), `0` = levantada.

O `server.py` do Felipe também funciona: basta trocar o `HOST` dele para o IP do PC da ponte.

### 4. Replay no RViz (opcional)

Precisa de tela (Linux com X11). No host, uma vez por sessão: `xhost +local:`. Depois, em outro terminal:

```bash
docker run --rm -it --net=host --ipc=host -e DISPLAY=$DISPLAY -v /tmp/.X11-unix:/tmp/.X11-unix plotter_ponte replay
```

Quando um desenho terminar, o braço refaz o movimento no RViz (`replay velocidade:=2.0` para acelerar).

### 5. Testar sem o robô

```bash
# terminal 1: ESP32 falso
docker run --rm -it --net=host --ipc=host plotter_ponte esp_falso
# terminal 2: ponte apontando para o falso
docker run --rm -it --net=host --ipc=host plotter_ponte teste
# terminal 3: enviar um desenho
python3 desenho/enviar_csv.py 127.0.0.1 --forcar
```

O terminal 3 deve terminar com `fim do desenho: ... amostras de log`.

### Atalhos da imagem

| Comando (`docker run ... plotter_ponte <comando>`) | O que roda |
|---|---|
| `ponte` (padrão) | as duas pontes, com `IP_ESP` e `PORTA_ESP` |
| `replay` | `replay_logs` + `robot_state_publisher` + RViz |
| `esp_falso` | ESP32 falso na porta 13416 |
| `teste` | as pontes apontando para `127.0.0.1:13416` |
| `bash` | um terminal com o ROS carregado (`ros2 topic list`, `ros2 topic echo ...`, `rqt_graph`) |

Para ver os tópicos com a ponte rodando: `docker run --rm -it --net=host --ipc=host plotter_ponte bash` e depois
`ros2 topic list` ou `ros2 topic echo /plotter/para_esp`.

---

## Sem a imagem (container de desenvolvimento `ros`)

```bash
docker start -ai ros
cd /plotter_ws/ros2_ws && colcon build --symlink-install && source install/setup.bash
ros2 launch plotter_ponte ponte.launch.py ip_esp:=192.168.0.6
ros2 launch plotter_ponte replay.launch.py                 # opcional, outro terminal
```

---

## Pendências conhecidas (no firmware, não no ROS)

1. **Desenhos com mais de 113 pontos.** No `drawing_receive` (`drawing.c`), o desenho inteiro é lido
   para o `tcp_buf` de 1024 B do `tcp.c` antes de ir para a PSRAM. Acima de 113 pontos (9 B cada),
   esse buffer estoura e corrompe a memória. O `enviar_csv.py` recusa nesse caso, a menos que você
   use `--forcar`. Correção sugerida: ler direto para o buffer do desenho,
   `tcp_read_exact_wrap(sock, buf->deltas, payload_len)`, em vez de `tcp_read_exact` + `memcpy`.
2. **Referencial das coordenadas.** O `enviar_csv.py` manda x e y em cm **medidos do eixo do ombro**
   (`x_robo`, `y_robo` do software de desenho), que é o que a `inverse_kinematics` do firmware usa.
   O `server.py` do Felipe só aceita 0 < x < 29,7 e 0 < y < 42, que parece ser o referencial da folha.
   Confirmar com o Felipe qual referencial o ESP32 espera antes do primeiro desenho real.
3. **Logs só cobrem 30 s.** O buffer do `logs.c` (87000 B) guarda 3000 amostras a 100 Hz. Num desenho
   mais longo, os logs e o replay saem cortados.
4. **Encoder.** No `felipe_temp/esp_side/src/encoder.c`, o `encoder_get_degrees` ainda é um stub
   (`return 1.33f`). Com ele, os logs e o replay mostram o braço parado.

## Dados do motor (JGB37-520, informados pelo Guilherme)

- 107 rpm sem carga, ~85 rpm com carga; torque com carga 1,2 kgf.cm (saída da caixa).
- Polias 3:1: na junta, ~28 rpm (170°/s) e ~3,6 kgf.cm. O desenho pede no máximo ~22°/s.
- **Confirmar na etiqueta a redução interna do motor.** A simulação usa 1:56 (o que dá 107 rpm);
  ela define os pulsos do encoder (`S.caixa` na seção 1).

## Simulação MATLAB

1. `python3 desenho/servidor.py` (abre o desenho no navegador) e desenhe. A cada traço o desenho é
   gravado em `desenho/coordenadas.csv`.
2. No MATLAB: `cd simulacao`, `plotter_interativo`, forma **Desenho da tela**, **Desenhar**.

Verificação: cinemática correta; A3 inteira alcançável com cotovelo q2 > 0, longe das singularidades;
mesmas medidas no software de desenho; motor 2 sobre o elo 1 modelado certo. Com o motor novo, o
desenho de exemplo (casa) dá 52 s e erro máximo de 0,51 mm. A inversa usa o lado do cotovelo em que
o braço está; se ele estiver com q2 < 0, parte da folha (~3%) fica fora dos limites.
