"""Nó ponte_esp: finge ser o drawing para o ESP32.

- assina /plotter/para_esp e escreve esses bytes no socket TCP do ESP32;
- tudo o que o ESP32 responde é publicado em /plotter/do_esp.
Não entende o protocolo: só passa bytes, na ordem.
"""
import array
import socket
import threading

import rclpy
from rclpy.node import Node
from rclpy.qos import QoSProfile, ReliabilityPolicy, HistoryPolicy
from std_msgs.msg import UInt8MultiArray

# reliable + keep_all: nenhum pedaço se perde e a ordem é mantida
QOS = QoSProfile(depth=1000, reliability=ReliabilityPolicy.RELIABLE,
                 history=HistoryPolicy.KEEP_ALL)
PORTA = 13415


class PonteEsp(Node):
    def __init__(self):
        super().__init__('ponte_esp')
        self.ip = self.declare_parameter('ip_esp', '192.168.0.6').value
        self.porta = self.declare_parameter('porta_esp', PORTA).value
        self.pub = self.create_publisher(UInt8MultiArray, 'plotter/do_esp', QOS)
        self.create_subscription(UInt8MultiArray, 'plotter/para_esp', self.para_esp, QOS)
        self.sock = None
        self.lock = threading.Lock()
        self.get_logger().info(f'esperando o drawing; o ESP32 é {self.ip}:{self.porta}')

    def para_esp(self, m):
        with self.lock:

            # conecta só quando chega o primeiro comando
            if self.sock is None:
                self.sock = socket.create_connection((self.ip, self.porta), timeout=5)
                self.sock.settimeout(None)
                threading.Thread(target=self.leitor, args=(self.sock,), daemon=True).start()
                self.get_logger().info(f'conectado ao ESP32 {self.ip}:{self.porta}')

            # Repassa ao esp
            self.sock.sendall(bytes(m.data))

    def leitor(self, sock):
        while (b := sock.recv(4096)):
            self.pub.publish(UInt8MultiArray(data=array.array('B', b)))
        with self.lock:
            self.sock = None
        self.get_logger().info('ESP32 fechou a conexão')


def main():
    rclpy.init()
    rclpy.spin(PonteEsp())


if __name__ == '__main__':
    main()
