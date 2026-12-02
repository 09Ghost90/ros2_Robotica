"""Nó replay_logs: mostra no RViz o movimento que o robô acabou de fazer.

Escuta /plotter/do_esp (as respostas do ESP32 que a ponte_esp publica).
Quando chega o LOG_END com os logs do desenho (logs.h, 100 amostras/s),
publica os ângulos LIDOS dos encoders em /joint_states respeitando o tempo
de cada amostra. Não muda nada nas pontes nem no firmware.

Parâmetro: velocidade (1.0 = tempo real, 2.0 = duas vezes mais rápido)
"""
import threading
import time

import rclpy
from rclpy.node import Node
from rclpy.qos import QoSProfile, ReliabilityPolicy, HistoryPolicy
from sensor_msgs.msg import JointState
from std_msgs.msg import UInt8MultiArray

from plotter_ponte.protocolo import LOG, LOG_END, Separador

QOS = QoSProfile(depth=1000, reliability=ReliabilityPolicy.RELIABLE,
                 history=HistoryPolicy.KEEP_ALL)
JUNTAS = ['ombro', 'cotovelo', 'caneta_servo', 'polia_motor1', 'polia_motor2']
RELACAO_POLIA = 3.0   # GT2 20T -> 60T, só para as polias girarem no desenho


class ReplayLogs(Node):
    def __init__(self):
        super().__init__('replay_logs')
        self.velocidade = float(self.declare_parameter('velocidade', 1.0).value)
        self.pub = self.create_publisher(JointState, 'joint_states', 10)
        self.create_subscription(UInt8MultiArray, 'plotter/do_esp', self.do_esp, QOS)
        self.separador = Separador()
        self.ultima = (0.0, 0.0)   # braço na posição zero até o primeiro replay
        self.tocando = False
        self.create_timer(1.0, self.manter_pose)

    def do_esp(self, m):
        for cmd, payload in self.separador.alimentar(bytes(m.data)):
            if cmd == LOG_END:
                amostras = [LOG.unpack_from(payload, i)
                            for i in range(0, len(payload) - LOG.size + 1, LOG.size)]
                self.get_logger().info(f'logs recebidos: {len(amostras)} amostras '
                                       f'({len(amostras) / 100:.1f} s). Começando o replay.')
                threading.Thread(target=self.tocar, args=(amostras,), daemon=True).start()

    def tocar(self, amostras):
        self.tocando = True
        t0_esp, t0 = None, time.monotonic()
        for _tipo, ts, q0, q1, *_resto in amostras:
            if t0_esp is None:
                t0_esp = ts
            espera = t0 + (ts - t0_esp) / self.velocidade - time.monotonic()
            if espera > 0:
                time.sleep(espera)
            self.publicar(q0, q1)
        self.tocando = False
        self.get_logger().info('replay terminado')

    def publicar(self, q0, q1):
        self.ultima = (q0, q1)
        js = JointState()
        js.header.stamp = self.get_clock().now().to_msg()
        js.name = JUNTAS
        js.position = [q0, q1, 0.0, RELACAO_POLIA * q0, RELACAO_POLIA * q1]
        self.pub.publish(js)

    def manter_pose(self):
        # republica a última pose de vez em quando para o RViz não "perder" o braço
        if not self.tocando:
            self.publicar(*self.ultima)


def main():
    rclpy.init()
    rclpy.spin(ReplayLogs())


if __name__ == '__main__':
    main()
