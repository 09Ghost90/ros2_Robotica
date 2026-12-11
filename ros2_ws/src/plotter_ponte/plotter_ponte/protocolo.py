"""O protocolo do firmware (include/tcp.h) em Python. Tudo little-endian e packed.

As pontes NÃO usam este arquivo (elas só passam bytes). Ele serve para o
replay_logs e o estado_robo decodificarem o que o ESP32 manda.
"""
import collections
import struct

DRAW, MOVE, RECEIVE_DRAWING, END, PID_PARAMS, LOG_DATA, LOG_END, PING = range(1, 9)

HEADER = struct.Struct('<Ii')   # cmd (enum, 4 B) + payload_size (size_t, 4 B no ESP32)
PONTO = struct.Struct('<ffB')   # points2D: x, y [cm], pen

# ---- usado pelo replay_logs ----
LOG = struct.Struct('<B7f')     # logs_data (logs.h), 29 B
CAMPOS_LOG = ('type', 'timestamp', 'reading_angle0', 'reading_angle1',
              'pid_output_arm0', 'pid_output_arm1', 'cmd_angle0', 'cmd_angle1')

# Quadros do ESP que trazem payload de verdade. Nas respostas de status
# (MOVE, RECEIVE_DRAWING, PID_PARAMS) o payload_size é o código 0 / -1
# e não vem nada depois do header.
COM_PAYLOAD = {LOG_DATA, LOG_END}


class Separador:
    """Junta os pedaços de bytes que chegam e devolve quadros inteiros (cmd, payload)."""

    def __init__(self):
        self.buf = bytearray()

    def alimentar(self, pedaco):
        self.buf += pedaco
        quadros = []
        while len(self.buf) >= HEADER.size:
            cmd, tam = HEADER.unpack_from(self.buf)
            n = tam if cmd in COM_PAYLOAD else 0
            if len(self.buf) < HEADER.size + n:
                break
            quadros.append((cmd, bytes(self.buf[HEADER.size:HEADER.size + n])))
            del self.buf[:HEADER.size + n]
        return quadros


# ---- usado por replay_logs e estado_robo: juntas do plotter.urdf ----
JUNTAS = ['ombro', 'cotovelo', 'caneta_servo', 'polia_motor1', 'polia_motor2']
RELACAO_POLIA = 3.0        # GT2 20T -> 60T, só para as polias girarem no desenho
CANETA_ABAIXADA = -0.014   # caneta_servo (prismática, m): limite de baixo do URDF


def posicoes_urdf(q0, q1, caneta_abaixada=False):
    """Posições de JUNTAS para o /joint_states; q0, q1 em rad."""
    return [q0, q1, CANETA_ABAIXADA if caneta_abaixada else 0.0,
            RELACAO_POLIA * q0, RELACAO_POLIA * q1]


# ---- usado pelo estado_robo: stream UDP de estado do firmware ----
# main_control/main/include/ros_stream.h (ros_stream_packet), um datagrama a cada
# ~100 ms, sempre, desenhando ou não. Mudou o formato lá, muda o MAGIC e aqui.
PORTA_ESTADO = 13417
ESTADO = struct.Struct('<4sII10fbB')   # 54 B
MAGIC_ESTADO = b'SCR1'
FLAG_MOTORES_LIGADOS = 0x01
FLAG_SENSORES_OK = 0x02

Estado = collections.namedtuple('Estado', [
    'seq',          # +1 a cada pacote: buraco = pacote perdido
    't_ms',         # desde o boot do ESP32
    'q_medido',     # (ombro, cotovelo) lidos nos AS5048A, rad
    'q_alvo',       # (ombro, cotovelo) que o controle persegue, rad
    'duty',         # (ombro, cotovelo) aplicado nos motores, %
    'caneta_folha',  # caneta pela FK das juntas medidas, cm na folha do firmware
    'caneta_base',  # a mesma, cm a partir do eixo do ombro (frame base do URDF)
    'caneta',       # -1 = ainda não comandada, 0 = levantada, 1 = no papel
    'motores_ligados',
    'sensores_ok',  # False: q_medido é a última leitura boa
])


def decodificar_estado(dado):
    """Estado do pacote UDP do ESP32, ou None se não for um pacote válido."""
    if len(dado) != ESTADO.size or dado[:4] != MAGIC_ESTADO:
        return None
    (_, seq, t_ms, q0, q1, a0, a1, d0, d1,
     fx, fy, bx, by, caneta, flags) = ESTADO.unpack(dado)
    return Estado(seq, t_ms, (q0, q1), (a0, a1), (d0, d1), (fx, fy), (bx, by), caneta,
                  bool(flags & FLAG_MOTORES_LIGADOS), bool(flags & FLAG_SENSORES_OK))
