# Braço plotter: SCARA 2R + ESP32 + ROS 2

O robô desenha numa folha A3. O software de desenho gera um CSV, o ROS 2 leva os pontos até o
ESP32 e o ESP32 faz a cinemática inversa, o PID dos motores e leitura dos sensores e atuação da caneta.

```
software de desenho ──TCP──> [ponte_drawing] ══ ROS 2 ══> [ponte_esp] ──TCP──> ESP32
  (cliente/enviar_csv.py     /plotter/para_esp            /plotter/do_esp      (firmware do Felipe)
   ou server.py)                                │
                                                └──> [replay_logs] ──/joint_states──> RViz (opcional)

ESP32 ──UDP 13417, a cada 100 ms──> [estado_robo] ──/joint_states──> RViz (ao vivo, opcional)
```

O ESP32 e o software de desenho continuam falando TCP, exatamente como antes. Nenhum dos dois sabe
que o ROS 2 está no meio: o desenho conecta na ponte como se fosse o ESP32, e a ponte conecta no
ESP32 como se fosse o desenho.

## Estrutura

| Pasta | O que tem |
|---|---|
| `ros2_ws/src/plotter_ponte` | **Pacote ROS 2** (Python): as duas pontes, o replay dos logs, ESP32 falso, cliente de teste, launch, URDF do braço |
| `Dockerfile`, `docker/` | Imagem Docker com o pacote pronto para rodar |
| `cliente/enviar_csv.py` | Manda um CSV para o robô (pela ponte ou direto no ESP32) e salva os logs do desenho |

## Os nós ROS 2 (`plotter_ponte`)

| Nó | O que faz |
|---|---|
| `ponte_drawing` | Servidor TCP na porta **13415** (finge ser o ESP32). O que o desenho manda vai para `/plotter/para_esp`; o que chega em `/plotter/do_esp` volta para o desenho |
| `ponte_esp` | Cliente TCP do ESP32 (parâmetros `ip_esp`, `porta_esp`). Repassa `/plotter/para_esp` para o ESP32 e publica as respostas em `/plotter/do_esp` |
| `replay_logs` | Opcional. Pega os logs que o ESP32 manda no fim do desenho e publica em `/joint_states`, no tempo certo, para o RViz mostrar o movimento |
| `estado_robo` | Opcional. Escuta o estado que o ESP32 manda por UDP (porta **13417**) a cada 100 ms, desenhando ou não, e publica em `/joint_states` e `/plotter/*`. Veja "Robô ao vivo" |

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
python3 cliente/enviar_csv.py IP_DO_PC_DA_PONTE meu_desenho.csv
```

Se for no mesmo PC da ponte, o IP é `127.0.0.1`. O script:
1. lê o CSV e mostra quantos pontos e a faixa de x e y;
2. manda o desenho (`RECEIVE_DRAWING`) e espera o ESP32 confirmar;
3. manda desenhar (`DRAW`), espera o fim e salva os logs em `logs_AAAAMMDD_HHMMSS.csv`, na pasta onde você rodou o comando;
4. encerra (`END`).

**Referencial das coordenadas:** 1º quadrante do plano xy sobre a folha A3, em cm.
O eixo x é a borda de 42 cm do lado da base do robô, e o y vai da base para longe dela.
Visto de cima, com o robô embaixo, o (0, 0) é o canto inferior esquerdo da folha.

```
            y (cm)
     29,7 ┌──────────────────────────┐
          │          folha A3        │
          │                          │
        0 └──────────────────────────┘ x (cm)
          0          [robô]         42
```

CSV aceitos (pela primeira linha):
- `pen,x,y` em cm, já nesse referencial (o formato do `server.py` do Felipe).
- `traco,x_mm,y_mm,caneta,...`, do software de desenho antigo (origem no centro da folha),
  convertido para esse referencial.

Pontos fora da folha (x fora de 0 a 42 ou y fora de 0 a 29,7) são recusados.

Caneta: `1` = abaixada (riscando), `0` = levantada.

O `server.py` do Felipe também funciona: basta trocar o `HOST` dele para o IP do PC da ponte.

### 4. Replay no RViz (opcional)

Precisa de tela (Linux com X11). No host, uma vez por sessão: `xhost +local:`. Depois, em outro terminal:

```bash
docker run --rm -it --net=host --ipc=host -e DISPLAY=$DISPLAY -v /tmp/.X11-unix:/tmp/.X11-unix plotter_ponte replay
```

Quando um desenho terminar, o braço refaz o movimento no RViz (`replay velocidade:=2.0` para acelerar).

### 4b. Robô ao vivo no RViz (opcional)

O firmware manda o estado do robô por UDP para um IP fixo, sempre, desenhando ou não, numa tarefa
de baixa prioridade separada do controle. Antes de gravar o firmware, coloque o IP do PC do ROS
(`make ip`) em `ROS_STREAM_IP`, no `main_control/main/include/ros_stream.h` do repositório do
firmware. O firewall do PC precisa aceitar UDP na 13417.

```bash
make ao_vivo
# ou: docker run --rm -it --net=host --ipc=host -e DISPLAY=$DISPLAY -v /tmp/.X11-unix:/tmp/.X11-unix plotter_ponte ao_vivo
```

Não rode junto com o `replay` (os dois publicam `/joint_states`); com a `ponte` pode.

| Tópico | Tipo | O que tem |
|---|---|---|
| `/joint_states` | `sensor_msgs/JointState` | juntas **medidas** nos AS5048A (rad), nomes do URDF; `effort` = duty dos motores em % |
| `/plotter/juntas_alvo` | `sensor_msgs/JointState` | alvo do controle, `ombro` e `cotovelo` (rad) |
| `/plotter/caneta` | `geometry_msgs/PointStamped` | ponta da caneta pela cinemática do firmware, frame `base` (m) |
| `/plotter/caneta_estado` | `std_msgs/Int8` | -1 ainda não comandada, 0 levantada, 1 no papel |
| `/plotter/motores_ligados` | `std_msgs/Bool` | motores ligados |
| `/plotter/sensores_ok` | `std_msgs/Bool` | `False`: o firmware parou de ler as juntas e as posições são as últimas boas |

Parâmetros do `estado_robo`: `porta` (13417), `ip_esp` (vazio = aceita de qualquer IP), `frame_id` (`base`).
O formato do pacote (54 bytes, `<4sII10fbB`) está em `plotter_ponte/protocolo.py` e tem que bater com
o `ros_stream.h` do firmware.

### 5. Testar sem o robô

```bash
# terminal 1: ESP32 falso
docker run --rm -it --net=host --ipc=host plotter_ponte esp_falso
# terminal 2: ponte apontando para o falso
docker run --rm -it --net=host --ipc=host plotter_ponte teste
# terminal 3: enviar um desenho
python3 cliente/enviar_csv.py 127.0.0.1 meu_desenho.csv --forcar
```

O terminal 3 deve terminar com `fim do desenho: ... amostras de log`.

### Atalhos da imagem

| Comando (`docker run ... plotter_ponte <comando>`) | O que roda |
|---|---|
| `ponte` (padrão) | as duas pontes, com `IP_ESP` e `PORTA_ESP` |
| `replay` | `replay_logs` + `robot_state_publisher` + RViz |
| `ao_vivo` | `estado_robo` + `robot_state_publisher` + RViz |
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
ros2 launch plotter_ponte ao_vivo.launch.py                # opcional, no lugar do replay
```

---

## Pendências conhecidas (no firmware, não no ROS)

1. **Desenhos com mais de 113 pontos.** No `drawing_receive` (`drawing.c`), o desenho inteiro é lido
   para o `tcp_buf` de 1024 B do `tcp.c` antes de ir para a PSRAM. Acima de 113 pontos (9 B cada),
   esse buffer estoura e corrompe a memória. O `enviar_csv.py` recusa nesse caso, a menos que você
   use `--forcar`. Correção sugerida: ler direto para o buffer do desenho,
   `tcp_read_exact_wrap(sock, buf->deltas, payload_len)`, em vez de `tcp_read_exact` + `memcpy`.
2. **Referencial das coordenadas.** O protocolo usa o referencial da folha (1º quadrante, acima).
   A `inverse_kinematics` do firmware (`robot_solver.c`) trabalha medindo a partir do eixo do ombro,
   então o ESP32 precisa converter antes da cinemática. Com a folha centrada na frente do robô e a
   borda a 13 cm do ombro (medida do CAD; confirmar no robô montado):
   `x_ombro = y_folha + 13` e `y_ombro = 21 - x_folha`.
   O `server.py` do Felipe também precisa trocar a checagem para 0 < x < 42 e 0 < y < 29,7.
3. **Logs só cobrem 30 s.** O buffer do `logs.c` (87000 B) guarda 3000 amostras a 100 Hz. Num desenho
   mais longo, os logs e o replay saem cortados.
4. **Encoder.** No `felipe_temp/esp_side/src/encoder.c`, o `encoder_get_degrees` ainda é um stub
   (`return 1.33f`). Com ele, os logs e o replay mostram o braço parado.
