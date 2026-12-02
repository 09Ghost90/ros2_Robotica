"""O protocolo do firmware (include/tcp.h) em Python. Tudo little-endian e packed.

As pontes NÃO usam este arquivo (elas só passam bytes). Ele serve para o
esp_falso e o cliente_teste conversarem igual ao ESP32 e ao drawing.
"""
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
