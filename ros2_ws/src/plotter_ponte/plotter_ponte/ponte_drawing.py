"""Nó ponte_drawing: finge ser o ESP32 para o drawing (servidor TCP 13415).
Tudo o que o drawing manda vai para /plotter/para_esp; o que chega em
/plotter/do_esp volta para o drawing. Só passa bytes, na ordem."""
import array
import socket
import threading

import rclpy
from rclpy.node import Node
from rclpy.qos import QoSProfile, ReliabilityPolicy, HistoryPolicy
from std_msgs.msg import UInt8MultiArray

QOS = QoSProfile(depth=1000, reliability=ReliabilityPolicy.RELIABLE,
                 history=HistoryPolicy.KEEP_ALL)
PORTA = 13415


class PonteDrawing(Node):
    def __init__(self):
        super().__init__('ponte_drawing')
        self.pub = self.create_publisher(UInt8MultiArray, 'plotter/para_esp', QOS)
        self.create_subscription(UInt8MultiArray, 'plotter/do_esp', self.do_esp, QOS)
        self.conn = None
        threading.Thread(target=self.servidor, daemon=True).start()

    def servidor(self):
        s = socket.socket()
        s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        s.bind(('0.0.0.0', PORTA))
        s.listen(1)
        while True:
            self.conn, addr = s.accept()
            self.get_logger().info(f'drawing conectou: {addr}')
            while (b := self.conn.recv(4096)):
                self.pub.publish(UInt8MultiArray(data=array.array('B', b)))
            self.conn = None
            self.get_logger().info('drawing desconectou')

    def do_esp(self, m):
        if self.conn:
            self.conn.sendall(bytes(m.data))


def main():
    rclpy.init()
    rclpy.spin(PonteDrawing())


if __name__ == '__main__':
    main()
