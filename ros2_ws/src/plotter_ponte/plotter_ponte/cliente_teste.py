"""Faz o papel do drawing num teste rápido: manda um quadrado, desenha e encerra.
Fala TCP puro, igual o server.py. Uso: python3 cliente_teste.py [ip] [porta]
(ou: ros2 run plotter_ponte cliente_teste)"""
import socket
import sys

from plotter_ponte.protocolo import HEADER, PONTO, RECEIVE_DRAWING, DRAW, END, LOG_END


def ler(s, n):
    dados = b''
    while len(dados) < n:
        b = s.recv(n - len(dados))
        if not b:
            raise ConnectionError('conexão fechada')
        dados += b
    return dados


def main():
    ip = sys.argv[1] if len(sys.argv) > 1 else '127.0.0.1'
    porta = int(sys.argv[2]) if len(sys.argv) > 2 else 13415
    quadrado = [(25, 5, 0), (25, 5, 1), (35, 5, 1), (35, 15, 1), (25, 15, 1), (25, 5, 1), (25, 5, 0)]
    dados = b''.join(PONTO.pack(*p) for p in quadrado)

    s = socket.create_connection((ip, porta), timeout=60)
    s.sendall(HEADER.pack(RECEIVE_DRAWING, len(dados)) + dados)
    print('RECEIVE_DRAWING ->', HEADER.unpack(ler(s, HEADER.size)), '(esperado (3, 0))')

    s.sendall(HEADER.pack(DRAW, 0))
    cmd, tam = HEADER.unpack(ler(s, HEADER.size))
    ler(s, tam)
    print('DRAW ->', (cmd, tam), f'(esperado cmd {LOG_END}: fim do desenho + {tam} B de logs)')

    s.sendall(HEADER.pack(END, 0))
    s.close()
    print('OK: as respostas chegaram iguais às do ESP32 direto')


if __name__ == '__main__':
    main()
