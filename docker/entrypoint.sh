#!/bin/bash
# Atalhos da imagem plotter_ponte:
#   ponte      -> as duas pontes (padrão). Usa IP_ESP e PORTA_ESP.
#   replay     -> replay dos logs no RViz (precisa de tela: veja o README)
#   ao_vivo    -> robô ao vivo no RViz, pelo estado UDP do ESP32 (precisa de tela)
#   qualquer outro comando roda direto (ex.: bash)
set -e
source /opt/ros/humble/setup.bash
source /ws/install/setup.bash

case "$1" in
  ponte)
    exec ros2 launch plotter_ponte ponte.launch.py ip_esp:="$IP_ESP" porta_esp:="$PORTA_ESP" ;;
  replay)
    shift; exec ros2 launch plotter_ponte replay.launch.py "$@" ;;
  ao_vivo)
    shift; exec ros2 launch plotter_ponte ao_vivo.launch.py "$@" ;;
  *)
    exec "$@" ;;
esac
