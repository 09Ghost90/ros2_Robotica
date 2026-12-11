# Imagem da ponte ROS 2 entre o software de desenho (TCP) e o ESP32 (TCP).
#   docker build -t plotter_ponte .
#   docker run --rm -it --net=host --ipc=host -e IP_ESP=192.168.0.6 plotter_ponte
# Veja o README.md, seção "Docker".
FROM osrf/ros:humble-desktop

SHELL ["/bin/bash", "-c"]
WORKDIR /ws

# Só o pacote da ponte (o resto do repositório não entra na imagem)
COPY ros2_ws/src/plotter_ponte src/plotter_ponte
RUN source /opt/ros/humble/setup.bash \
 && colcon build \
 && rm -rf build log

COPY docker/entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh \
 && echo 'source /opt/ros/humble/setup.bash && source /ws/install/setup.bash' >> /root/.bashrc

# IP e porta do ESP32 (troque no docker run com -e IP_ESP=...)
ENV IP_ESP=192.168.0.6 \
    PORTA_ESP=13415

# 13415: porta onde o software de desenho conecta (ponte_drawing)
EXPOSE 13415
# 13417/udp: estado do robô que o ESP32 manda (estado_robo)
EXPOSE 13417/udp

ENTRYPOINT ["/entrypoint.sh"]
CMD ["ponte"]
