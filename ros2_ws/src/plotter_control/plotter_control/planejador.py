"""Nó planejador do plotter.

Serviços
  /plotter/desenhar (std_srvs/Trigger): lê o coordenadas.csv, calcula a trajetória
      e a cinemática inversa e começa a mandar as referências ("Enviar ao robô").
  /plotter/parar (std_srvs/Trigger): para no ponto atual e levanta a caneta.

Tópicos
  publica /plotter/referencia (std_msgs/Float32MultiArray): [q1, q2, caneta]
      q1, q2 em radianos (ombro, cotovelo); caneta de 0 (levantada) a 1 (no papel).
      Uma mensagem a cada 1/taxa_hz segundos enquanto desenha.
  assina  /plotter/estado (std_msgs/Float32MultiArray): [q1, q2] medidos pelo ESP32,
      em radianos. Usado como ponto de partida do próximo desenho. Sem ESP32,
      o nó parte da posição home e depois do fim do último desenho.

Parâmetros
  arquivo (str)            coordenadas.csv do software de desenho
  taxa_hz (float)          referências por segundo (padrão 50)
  q_inicial_graus (lista)  posição antes do primeiro desenho (padrão a home da simulação)
"""
import math

import rclpy
from rclpy.node import Node
from std_msgs.msg import Float32MultiArray
from std_srvs.srv import Trigger

from plotter_control.cinematica import Parametros, ler_desenho_csv, planejar


class Planejador(Node):
    def __init__(self):
        super().__init__('planejador')
        self.declare_parameter('arquivo', '/plotter_ws/desenho/coordenadas.csv')
        self.declare_parameter('taxa_hz', 50.0)
        self.declare_parameter('q_inicial_graus', list(Parametros.q_home))

        self.q_atual = list(self.get_parameter('q_inicial_graus').value)   # graus
        self.plano = None          # (q [graus], can) do desenho em andamento
        self.i = 0

        self.pub = self.create_publisher(Float32MultiArray, '/plotter/referencia', 10)
        self.create_subscription(Float32MultiArray, '/plotter/estado', self.cb_estado, 10)
        self.create_service(Trigger, '/plotter/desenhar', self.cb_desenhar)
        self.create_service(Trigger, '/plotter/parar', self.cb_parar)
        self.timer = None
        self.get_logger().info('Pronto. Para desenhar: ros2 service call /plotter/desenhar std_srvs/srv/Trigger')

    # --- serviços ---
    def cb_desenhar(self, _req, res):
        if self.plano is not None:
            res.success, res.message = False, 'já está desenhando (use /plotter/parar)'
            return res
        taxa = float(self.get_parameter('taxa_hz').value)
        P = Parametros(dt=1.0 / taxa)
        arquivo = self.get_parameter('arquivo').value
        try:
            tracos = ler_desenho_csv(P, arquivo)
        except (OSError, ValueError) as e:
            res.success, res.message = False, f'{arquivo}: {e}'
            return res
        t, _p, q, can, ok = planejar(P, tracos, self.q_atual)
        if not ok:
            res.success, res.message = False, 'há pontos fora do alcance ou dos limites das juntas'
            return res
        self.plano, self.i = (q, can), 0
        self.timer = self.create_timer(P.dt, self.cb_timer)
        res.success = True
        res.message = f'{len(tracos)} traços, {len(t)} referências, {t[-1]:.1f} s'
        self.get_logger().info('Desenhando: ' + res.message)
        return res

    def cb_parar(self, _req, res):
        if self.plano is None:
            res.success, res.message = True, 'nada em andamento'
            return res
        self.publica(self.q_atual, 0.0)          # fica onde está, caneta para cima
        self.encerra()
        res.success, res.message = True, 'parado, caneta levantada'
        self.get_logger().warn('Desenho interrompido')
        return res

    # --- envio das referências ---
    def cb_timer(self):
        q, can = self.plano
        self.publica(q[self.i], can[self.i])
        self.q_atual = [float(q[self.i, 0]), float(q[self.i, 1])]
        self.i += 1
        if self.i % max(1, len(can) // 10) == 0:
            self.get_logger().info(f'{100 * self.i // len(can)}%')
        if self.i >= len(can):
            self.get_logger().info('Desenho terminado')
            self.encerra()

    def publica(self, q_graus, caneta):
        msg = Float32MultiArray()
        msg.data = [math.radians(float(q_graus[0])), math.radians(float(q_graus[1])), float(caneta)]
        self.pub.publish(msg)

    def encerra(self):
        if self.timer is not None:
            self.timer.cancel()
            self.destroy_timer(self.timer)
            self.timer = None
        self.plano = None

    def cb_estado(self, msg):
        if len(msg.data) >= 2 and self.plano is None:
            self.q_atual = [math.degrees(msg.data[0]), math.degrees(msg.data[1])]


def main():
    rclpy.init()
    no = Planejador()
    try:
        rclpy.spin(no)
    except KeyboardInterrupt:
        pass
    finally:
        no.destroy_node()
        if rclpy.ok():
            rclpy.shutdown()


if __name__ == '__main__':
    main()
