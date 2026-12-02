"""ESP32 falso: imita o firmware (main.c) para testar as pontes sem o robô.

Servidor TCP na porta 13416 por padrão, para não brigar com a ponte_drawing
(13415) quando roda tudo no mesmo PC. Entende RECEIVE_DRAWING, MOVE,
PID_PARAMS, DRAW e END e responde igual ao main.c. No DRAW ele gera logs
(logs_data a 100 amostras/s, no máximo 3000, como o buffer do logs.c) de um
braço passando pelos pontos, para testar o replay_logs.

Uso: ros2 run plotter_ponte esp_falso   (ou com outra porta: ... esp_falso 13500)
"""
import math
import socket
import struct
import sys
import time

from plotter_ponte.protocolo import (HEADER, PONTO, LOG, DRAW, MOVE, RECEIVE_DRAWING,
                                     END, PID_PARAMS, LOG_END)

L1, L2 = 30.0, 20.0          # robot_solver.c [cm]
MAX_AMOSTRAS = 87000 // LOG.size


def ik(x, y):
    r2 = x * x + y * y
    c2 = (r2 - L1 * L1 - L2 * L2) / (2 * L1 * L2)
    if r2 < 1e-6 or abs(c2) > 1:
        return None
    q2 = -math.acos(c2)
    return math.atan2(y, x) - math.atan2(L2 * math.sin(q2), L1 + L2 * math.cos(q2)), q2


def gerar_logs(pontos):
    """Amostras a 100 Hz de um braço indo em linha reta (em juntas) de ponto a ponto."""
    dados, t, q = bytearray(), time.monotonic(), (0.0, 0.0)
    for x, y, _pen in pontos:
        alvo = ik(x, y)
        if alvo is None:
            continue
        for i in range(1, 51):                     # 0,5 s por trecho
            s = i / 50
            a = (q[0] + s * (alvo[0] - q[0]), q[1] + s * (alvo[1] - q[1]))
            if len(dados) // LOG.size < MAX_AMOSTRAS:
                dados += LOG.pack(0, t, a[0], a[1], 0.0, 0.0, alvo[0], alvo[1])
            t += 0.01
        q = alvo
    return bytes(dados)


def ler(conn, n):
    dados = b''
    while len(dados) < n:
        b = conn.recv(n - len(dados))
        if not b:
            raise ConnectionError
        dados += b
    return dados


def atender(conn):
    pontos = []
    while True:
        cmd, tam = HEADER.unpack(ler(conn, HEADER.size))
        if cmd == RECEIVE_DRAWING:
            dados = ler(conn, tam)
            pontos = [PONTO.unpack_from(dados, i) for i in range(0, tam, PONTO.size)]
            print(f'RECEIVE_DRAWING: {len(pontos)} pontos')
            conn.sendall(HEADER.pack(RECEIVE_DRAWING, 0))        # status ok
        elif cmd == MOVE:
            x, y = struct.unpack('<ff', ler(conn, 8))
            print(f'MOVE ({x:.1f}, {y:.1f})')
            conn.sendall(HEADER.pack(MOVE, 0))
        elif cmd == PID_PARAMS:
            print('PID_PARAMS', [round(k, 3) for k in struct.unpack('<6f', ler(conn, 24))])
            conn.sendall(HEADER.pack(PID_PARAMS, 0))
        elif cmd == DRAW:
            print(f'DRAW: "desenhando" {len(pontos)} pontos...')
            logs = gerar_logs(pontos)
            time.sleep(0.5)
            conn.sendall(HEADER.pack(LOG_END, len(logs)) + logs)  # igual ao logs_flush
            print(f'DRAW: fim, {len(logs) // LOG.size} amostras de log enviadas')
        elif cmd == END:
            print('END')
            return
        else:
            print(f'comando desconhecido: {cmd}')


def main():
    porta = int(sys.argv[1]) if len(sys.argv) > 1 else 13416
    s = socket.socket()
    s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    s.bind(('0.0.0.0', porta))
    s.listen(1)
    while True:
        print(f'ESP32 falso esperando na porta {porta}...')
        conn, addr = s.accept()
        print(f'conectou: {addr}')
        try:
            atender(conn)
        except ConnectionError:
            print('conexão caiu')
        finally:
            conn.close()


if __name__ == '__main__':
    main()
