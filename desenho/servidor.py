#!/usr/bin/env python3
"""Servidor local do software de desenho do plotter.

Rode:  python3 ~/plotter_ws/desenho/servidor.py
Ele abre o desenho no navegador (http://localhost:8765). A cada traço, a página
manda as coordenadas para cá e o servidor grava em desenho/coordenadas.csv,
que é o arquivo que a simulação MATLAB lê (forma "Desenho da tela").

Só aceita conexões do próprio computador (127.0.0.1). Só usa a biblioteca padrão.
"""
import http.server
import json
import os
import sys
import threading
import webbrowser

PASTA = os.path.dirname(os.path.abspath(__file__))
SAIDA = os.path.join(PASTA, 'coordenadas.csv')
PORTA = next((int(a) for a in sys.argv[1:] if a.isdigit()), 8765)
CABECALHO = 'traco,x_mm,y_mm,caneta,x_robo_mm,y_robo_mm'
LIMITE = 5 * 1024 * 1024  # 5 MB


class Handler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a, **k):
        super().__init__(*a, directory=PASTA, **k)

    def do_GET(self):
        if self.path in ('/', '/index.html'):
            self.send_response(302)
            self.send_header('Location', '/desenho_coordenadas.html')
            self.end_headers()
            return
        super().do_GET()

    def do_POST(self):
        if self.path != '/api/desenho':
            return self._json(404, {'ok': False, 'erro': 'rota desconhecida'})
        n = int(self.headers.get('Content-Length') or 0)
        if n <= 0 or n > LIMITE:
            return self._json(400, {'ok': False, 'erro': 'tamanho inválido'})
        texto = self.rfile.read(n).decode('utf-8', 'replace').replace('\r\n', '\n')
        if not texto.startswith(CABECALHO):
            return self._json(400, {'ok': False, 'erro': 'CSV fora do formato'})
        tmp = SAIDA + '.tmp'
        with open(tmp, 'w', encoding='utf-8') as f:
            f.write(texto)
        os.replace(tmp, SAIDA)  # troca de uma vez: o MATLAB nunca lê arquivo pela metade
        pontos = max(0, texto.count('\n') - 1)
        return self._json(200, {'ok': True, 'pontos': pontos, 'arquivo': SAIDA})

    def _json(self, codigo, dados):
        corpo = json.dumps(dados).encode()
        self.send_response(codigo)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(corpo)))
        self.end_headers()
        self.wfile.write(corpo)

    def log_message(self, fmt, *args):
        if self.command == 'POST' and len(args) > 1 and str(args[1]) == '200':
            sys.stderr.write('desenho salvo em %s\n' % SAIDA)


def main():
    srv = http.server.ThreadingHTTPServer(('127.0.0.1', PORTA), Handler)
    url = 'http://localhost:%d/' % PORTA
    print('Software de desenho em %s  (Ctrl+C para sair)' % url)
    print('Coordenadas vão para %s' % SAIDA)
    if '--sem-navegador' not in sys.argv:
        threading.Timer(0.5, webbrowser.open, (url,)).start()
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == '__main__':
    main()
