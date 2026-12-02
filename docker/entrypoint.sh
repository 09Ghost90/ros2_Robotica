#!/bin/bash
# Atalhos da imagem plotter_ponte:
#   ponte      -> as duas pontes (padrão). Usa IP_ESP e PORTA_ESP.
#   replay     -> replay dos logs no RViz (precisa de tela: veja o README)
#   esp_falso  -> ESP32 falso na porta 13416, para testar sem o robô
#   teste      -> ponte apontando para um esp_falso (127.0.0.1:13416)
#   qualquer outro comando roda direto (ex.: bash)
set -e
source /opt/ros/humble/setup.bash
source /ws/install/setup.bash

case "$1" in
  ponte)
    exec ros2 launch plotter_ponte ponte.launch.py ip_esp:="$IP_ESP" porta_esp:="$PORTA_ESP" ;;
  replay)
    shift; exec ros2 launch plotter_ponte replay.launch.py "$@" ;;
  esp_falso)
    exec ros2 run plotter_ponte esp_falso ;;
  teste)
    exec ros2 launch plotter_ponte ponte.launch.py ip_esp:=127.0.0.1 porta_esp:=13416 ;;
  *)
    exec "$@" ;;
esac
