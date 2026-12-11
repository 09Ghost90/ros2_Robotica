"""Nó estado_robo: a pose do robô ao vivo, desenhando ou não.

O firmware manda um pacote UDP de estado a cada ~100 ms para o IP deste PC
(ROS_STREAM_IP em main_control/main/include/ros_stream.h). Este nó escuta a
porta e publica:

  /joint_states              sensor_msgs/JointState  juntas MEDIDAS (rad), nos nomes do
                                                     plotter.urdf; effort = duty dos
                                                     motores em % (ombro, cotovelo)
  /plotter/juntas_alvo       sensor_msgs/JointState  o alvo do controle (rad)
  /plotter/caneta            geometry_msgs/PointStamped  ponta da caneta pela FK do
                                                     firmware, frame base, em m
  /plotter/caneta_estado     std_msgs/Int8   -1 = não comandada, 0 = levantada, 1 = no papel
  /plotter/motores_ligados   std_msgs/Bool
  /plotter/sensores_ok       std_msgs/Bool   False: o firmware parou de ler as juntas

Não fala com o ESP32 nem com as pontes: só escuta. Não rodar junto com o
replay_logs, que também publica /joint_states.

Parâmetros: porta (13417), ip_esp ('' = aceita de qualquer IP), frame_id ('base').
"""
import socket
import threading

import rclpy
from geometry_msgs.msg import PointStamped
from rclpy.node import Node
from sensor_msgs.msg import JointState
from std_msgs.msg import Bool, Int8

from plotter_ponte.protocolo import (ESTADO, JUNTAS, PORTA_ESTADO, decodificar_estado,
                                     posicoes_urdf)

SEM_DADOS_S = 1.0   # avisa se passar isto sem pacote (o ESP manda a cada 0,1 s)


class EstadoRobo(Node):
    def __init__(self):
        super().__init__('estado_robo')
        self.porta = int(self.declare_parameter('porta', PORTA_ESTADO).value)
        self.ip_esp = str(self.declare_parameter('ip_esp', '').value)
        self.frame_id = str(self.declare_parameter('frame_id', 'base').value)

        self.pub_juntas = self.create_publisher(JointState, 'joint_states', 10)
        self.pub_alvo = self.create_publisher(JointState, 'plotter/juntas_alvo', 10)
        self.pub_caneta = self.create_publisher(PointStamped, 'plotter/caneta', 10)
        self.pub_caneta_estado = self.create_publisher(Int8, 'plotter/caneta_estado', 10)
        self.pub_motores = self.create_publisher(Bool, 'plotter/motores_ligados', 10)
        self.pub_sensores = self.create_publisher(Bool, 'plotter/sensores_ok', 10)

        # DGRAM: Associado ao protocolo UDP envia e recebe mensagem independentes.
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)

        # Abrir a porta 13417
        self.sock.bind(('0.0.0.0', self.porta))

        self.sock.settimeout(SEM_DADOS_S)
        self.get_logger().info(
            f'escutando o estado do ESP32 em UDP {self.porta}'
            + (f' (só de {self.ip_esp})' if self.ip_esp else ''))
        threading.Thread(target=self.receber, daemon=True).start()

    def receber(self):
        ultimo_seq = None
        recebendo = False
        while rclpy.ok():
            try:
                # Um pacote por vez
                dado, origem = self.sock.recvfrom(256)
            except socket.timeout:
                if recebendo:
                    self.get_logger().warn(f'sem estado do ESP32 há {SEM_DADOS_S:.0f} s')
                    recebendo = False
                continue
            if self.ip_esp and origem[0] != self.ip_esp:
                continue
            
            # None se for inválido
            e = decodificar_estado(dado)
            if e is None:
                self.get_logger().warn(
                    f'pacote inválido de {origem[0]} ({len(dado)} B, esperado {ESTADO.size} B):'
                    ' firmware e protocolo.py com formatos diferentes?',
                    throttle_duration_sec=5.0)
                continue
            if not recebendo:
                self.get_logger().info(f'recebendo o estado de {origem[0]}')
                recebendo = True
            elif ultimo_seq is not None and e.seq < ultimo_seq:
                self.get_logger().info('o ESP32 reiniciou')
            elif ultimo_seq is not None and e.seq > ultimo_seq + 1:
                self.get_logger().debug(f'{e.seq - ultimo_seq - 1} pacotes perdidos')
            ultimo_seq = e.seq
            self.publicar(e)

    def publicar(self, e):
        agora = self.get_clock().now().to_msg()

        js = JointState()
        js.header.stamp = agora
        js.name = JUNTAS
        js.position = posicoes_urdf(*e.q_medido, caneta_abaixada=(e.caneta == 1))
        js.effort = [e.duty[0], e.duty[1], 0.0, 0.0, 0.0]
        self.pub_juntas.publish(js)

        alvo = JointState()
        alvo.header.stamp = agora
        alvo.name = JUNTAS[:2]
        alvo.position = list(e.q_alvo)
        self.pub_alvo.publish(alvo)

        p = PointStamped()
        p.header.stamp = agora
        p.header.frame_id = self.frame_id
        p.point.x = e.caneta_base[0] / 100.0
        p.point.y = e.caneta_base[1] / 100.0
        self.pub_caneta.publish(p)

        self.pub_caneta_estado.publish(Int8(data=e.caneta))
        self.pub_motores.publish(Bool(data=e.motores_ligados))
        self.pub_sensores.publish(Bool(data=e.sensores_ok))


def main():
    rclpy.init()
    rclpy.spin(EstadoRobo())


if __name__ == '__main__':
    main()
