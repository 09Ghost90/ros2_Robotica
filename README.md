# Braço plotter: SCARA 2R + ESP32 + ROS 2

Tudo o que é do projeto fica aqui. As versões antigas continuam em
`~/Documents/7º Periodo/Robótica` (não foram alteradas).

## Estrutura

| Pasta | O que tem | Estado |
|---|---|---|
| `desenho/desenho_coordenadas.html` + `servidor.py` | Software de desenho: desenha na A3 e grava sozinho `desenho/coordenadas.csv` | pronto |
| `simulacao/plotter_interativo.m` | Simulação MATLAB (simulação final): cinemática, trajetória, motores, encoder, servo | pronto; agora lê o CSV e salva os ângulos |
| `simulacao/meshes/` | Peças 3D do CAD usadas na simulação | pronto |
| `microros_ws/` | Workspace micro-ROS (ROS 2 Humble), com o micro-ROS Agent compilado | só o lado do PC |
| `ros2_ws/src/plotter_control` | Pacote ROS 2: nó `planejador` (trajetória + cinemática inversa, mesmos números do MATLAB) | escrito; falta compilar no container |
| firmware do ESP32 (a criar) | micro-ROS no ESP32: PID dos motores, encoders, servo | falta |

## Como usar hoje

1. `python3 ~/plotter_ws/desenho/servidor.py` (abre o desenho no navegador).
2. Desenhe. A cada traço o desenho é gravado em `desenho/coordenadas.csv` (selo "simulação: enviado").
3. No MATLAB: `cd ~/plotter_ws/simulacao`, `plotter_interativo`, forma **Desenho da tela**, **Desenhar**.
4. Se ficou bom, é esse desenho que vai para o robô (botão "Enviar ao robô", no passo 4 abaixo).

## Dados do motor (JGB37-520, informados pelo Guilherme)

- 107 rpm sem carga, ~85 rpm com carga; torque com carga 1,2 kgf.cm (saída da caixa).
- Polias 3:1: na junta, ~28 rpm (170°/s) e ~3,6 kgf.cm. O desenho pede no máximo ~22°/s.
- **Confirmar na etiqueta a redução interna do motor.** A simulação usa 1:56 (o que dá 107 rpm);
  ela define os pulsos do encoder (`S.caixa` na seção 1).

## ROS 2 (container Docker `ros`, imagem osrf/ros:humble-desktop)

```
cd /plotter_ws/ros2_ws && colcon build && source install/setup.bash
ros2 run plotter_control planejador
# outro terminal (docker exec -it ros bash, depois source /opt/ros/humble/setup.bash e install/setup.bash):
ros2 topic echo /plotter/referencia
ros2 service call /plotter/desenhar std_srvs/srv/Trigger
```

- `/plotter/referencia` (Float32MultiArray): [q1 rad, q2 rad, caneta 0..1], 50 por segundo.
- `/plotter/estado` (Float32MultiArray): [q1 rad, q2 rad] medidos, vindos do ESP32.
- `/plotter/desenhar` e `/plotter/parar` (std_srvs/Trigger).

## Fluxo final

desenho na tela → `coordenadas.csv` → simulação MATLAB (conferir) → "Enviar ao robô" →
nó ROS 2 (trajetória + cinemática inversa) → micro-ROS → ESP32 (PID, encoders, servo) → desenho real.

## Próximos passos

4. **Pacote ROS 2 `plotter_control` (Python).** Portar `direta`, `inversa`, `trajetoria` e `perfil`.
   O nó lê o `coordenadas.csv`, gera q1, q2 e caneta a cada 5 ms e publica para o ESP32.
   O botão "Enviar ao robô" do software de desenho chama esse nó.
   Conferência: a saída tem de bater com o `juntas.csv` da simulação.
5. **Firmware do ESP32 (PlatformIO + micro_ros_platformio).** Antes do ROS: testar cada motor sozinho
   (sentido de giro, pulsos por volta, PID). Depois: receber as referências, publicar a posição medida.
6. **Ligar PC e ESP32.** Rodar o micro-ROS Agent (começar por USB serial) e ver os tópicos com
   `ros2 topic list` / `ros2 topic echo`.
7. **Homing.** Fins de curso no ombro e no cotovelo para zerar os encoders ao ligar.
8. **Teste real.** Sem caneta → quadrado → desenho da tela, comparando com a simulação.

## Verificação da simulação final

Coerente: cinemática correta; A3 inteira alcançável com cotovelo q2 > 0, longe das singularidades;
mesmas medidas no software de desenho; motor 2 sobre o elo 1 modelado certo.
Com o motor novo, o desenho de exemplo (casa) dá 52 s e erro máximo de 0,51 mm.
Atenção: a inversa usa o lado do cotovelo em que o braço está; se ele estiver com q2 < 0,
parte da folha (~3%) fica fora dos limites.
