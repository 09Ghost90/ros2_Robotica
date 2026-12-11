import rclpy
from rclpy.node import Node
from geometry_msgs.msg import Point, PointStamped
from std_msgs.msg import Bool, Int8
from visualization_msgs.msg import Marker

class RastroCaneta(Node):
    def __init__(self):
        super().__init__('rastro_caneta')
        self.abaixada, self.ligados, self.anterior = False, False, None
        self.linha = Marker(type=Marker.LINE_LIST, action=Marker.ADD, ns='rastro')
        self.linha.scale.x = 0.0015                        # traço de 1,5 mm
        self.linha.color.b, self.linha.color.a = 0.8, 1.0  # azul
        self.linha.pose.orientation.w = 1.0
        self.pub = self.create_publisher(Marker, 'plotter/rastro', 10)
        self.create_subscription(PointStamped, 'plotter/caneta', self.caneta, 10)
        self.create_subscription(Int8, 'plotter/caneta_estado', self.estado, 10)
        self.create_subscription(Bool, 'plotter/motores_ligados', self.motores, 10)

    def estado(self, m):
        self.abaixada = (m.data == 1)

    def motores(self, m):
        if m.data and not self.ligados:   # desenho novo: apaga o anterior
            self.linha.points = []
        self.ligados = m.data

    def caneta(self, m):
        atual = Point(x=m.point.x, y=m.point.y, z=0.001)   # 1 mm acima da folha
        if self.abaixada and self.anterior is not None:
            self.linha.points += [self.anterior, atual]
        self.anterior = atual
        self.linha.header = m.header
        if self.linha.points:
            self.pub.publish(self.linha)
        else:
            self.pub.publish(Marker(header=m.header, ns='rastro', action=Marker.DELETE))

def main():
    rclpy.init()
    rclpy.spin(RastroCaneta())