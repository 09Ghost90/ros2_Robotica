#!/usr/bin/env python3
"""Envia um desenho (CSV) para o robô e manda desenhar.

Fala o mesmo protocolo TCP do firmware do ESP32 (felipe_temp/esp_side). Pode
mandar direto para o ESP32 ou para a ponte ROS 2 (o container plotter_ponte),
que repassa para o ESP32 sem ele perceber. Só usa a biblioteca padrão.

Uso: python3 enviar_csv.py IP_DA_PONTE desenho.csv
  (outras opções: --porta 13415, --sem-desenhar, --forcar)
Os logs do desenho são salvos no diretório atual (logs_AAAAMMDD_HHMMSS.csv).

Formatos de CSV aceitos (pela primeira linha):
  - o do software de desenho: traco,x_mm,y_mm,caneta,x_robo_mm,y_robo_mm
    usa x_robo_mm e y_robo_mm (medidos do eixo do ombro) convertidos para cm;
  - pen,x,y (em cm, já no referencial do robô), o formato do server.py.
Caneta: 1 = abaixada (riscando), 0 = levantada.
"""
import argparse
import csv
import os
import socket
import struct
import time

# include/tcp.h
DRAW, MOVE, RECEIVE_DRAWING, END, PID_PARAMS, LOG_DATA, LOG_END = 1, 2, 3, 4, 5, 6, 7
HEADER = struct.Struct('<Ii')    # cmd + payload_size (packed, little-endian)
PONTO = struct.Struct('<ffB')    # points2D: x, y [cm], pen
LOG = struct.Struct('<B7f')      # logs_data
CAMPOS_LOG = ['type', 'timestamp', 'reading_angle0', 'reading_angle1',
              'pid_output_arm0', 'pid_output_arm1', 'cmd_angle0', 'cmd_angle1']

MAX_PONTOS_FIRMWARE = 1024 // PONTO.size

# recv: Função que recebe os dados de conexão TCP.

FOLHA_X = 42.0
FOLHA_Y = 29.7

def ler_csv(caminho):
    pontos = []
    with open(caminho, newline='', encoding='utf-8') as f:
        leitor = csv.DictReader(f)
        campos = leitor.fieldnames or []

        if {'caneta', 'x_mm', 'y_mm'} <= set(campos):
            for l in leitor:
                x = FOLHA_X / 2 - float(l['y_mm']) / 10
                y = FOLHA_X / 2 - float(l['x_mm']) / 10

                if float(l['caneta']) > 0:
                    pen = 1
                else:
                    pen = 0

                pontos.append((x, y, pen))

        elif {'pen', 'x', 'y'} <= set(campos):
            for l in leitor:
                pontos.append((float(l['x']), float(l['y']), 1 if float(l['pen']) > 0 else 0))
        else:
            raise SystemExit(f'CSV sem as colunas esperadas: {campos}')
    if not pontos:
        raise SystemExit('CSV vazio')
    return pontos

def ler(sock, n):
    bytes = b''
    while len(bytes) < n:
        pedaco = sock.recv(n - len(bytes))
        if not pedaco:
            raise ConnectionError('a conexão foi fechada')
        bytes += pedaco
    return bytes

def main():
    ap = argparse.ArgumentParser(description='Envia um CSV de desenho para o robô.')
    ap.add_argument('host', help='IP do PC com a ponte ROS 2 (ou do ESP32)')
    ap.add_argument('csv', help='arquivo CSV do desenho')
    ap.add_argument('--porta', type=int, default=13415)
    ap.add_argument('--sem-desenhar', action='store_true', help='só envia, não manda DRAW')
    ap.add_argument('--forcar', action='store_true',
                    help=f'envia mesmo com mais de {MAX_PONTOS_FIRMWARE} pontos')
    a = ap.parse_args()

    pontos = ler_csv(a.csv)
    xs, ys = [p[0] for p in pontos], [p[1] for p in pontos]

    # Exibir pontos
    print(f'{len(pontos)} pontos de {a.csv}')
    print(f'  x: {min(xs):.1f} a {max(xs):.1f} cm   y: {min(ys):.1f} a {max(ys):.1f} cm')

    if len(pontos) > MAX_PONTOS_FIRMWARE and not a.forcar:
        raise SystemExit(
            f'O firmware atual só aguenta {MAX_PONTOS_FIRMWARE} pontos por desenho '
            f'(buffer de 1024 B no tcp.c). Simplifique o desenho, corrija o firmware '
            f'(veja o README) ou use --forcar.')

    dados = b''.join(PONTO.pack(x, y, pen) for x, y, pen in pontos)
    s = socket.create_connection((a.host, a.porta), timeout=10)
    print(f'conectado em {a.host}:{a.porta}')
    try:
        s.sendall(HEADER.pack(RECEIVE_DRAWING, len(dados)) + dados)
        cmd, status = HEADER.unpack(ler(s, HEADER.size))
        if cmd != RECEIVE_DRAWING or status != 0:
            raise SystemExit(f'o ESP32 recusou o desenho (resposta {cmd}, {status})')
        print('desenho recebido pelo ESP32')

        if not a.sem_desenhar:
            s.sendall(HEADER.pack(DRAW, 0))
            print('desenhando... (espera o fim e os logs)')
            s.settimeout(None)
            cmd, tam = HEADER.unpack(ler(s, HEADER.size))
            if cmd != LOG_END:
                raise SystemExit(f'resposta inesperada ao DRAW: {cmd}')
            bruto = ler(s, tam)
            amostras = [LOG.unpack_from(bruto, i) for i in range(0, tam - LOG.size + 1, LOG.size)]
            nome = os.path.join(os.getcwd(), time.strftime('logs_%Y%m%d_%H%M%S.csv'))
            with open(nome, 'w', newline='') as f:
                w = csv.writer(f)
                w.writerow(CAMPOS_LOG)
                w.writerows(amostras)
            print(f'fim do desenho: {len(amostras)} amostras de log em {nome}')
        s.sendall(HEADER.pack(END, 0))
    finally:
        s.close()


if __name__ == '__main__':
    main()
