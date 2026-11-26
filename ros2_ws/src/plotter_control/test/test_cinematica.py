"""Testes da cinemática (rodam sem ROS: python3 -m pytest test/)."""
import numpy as np

from plotter_control.cinematica import Parametros, direta, inversa, ler_desenho_csv, planejar

P = Parametros()


def test_a3_inteira_alcancavel_com_cotovelo_positivo():
    xs = np.linspace(P.folha[0], P.folha[1], 60)
    ys = np.linspace(P.folha[2], P.folha[3], 80)
    X, Y = np.meshgrid(xs, ys)
    q, ok = inversa(P, X.ravel(), Y.ravel(), lado=1)
    assert ok.all()
    x, y = direta(P, q)
    assert np.allclose(x, X.ravel()) and np.allclose(y, Y.ravel())


def test_desenho_quadrado(tmp_path):
    arq = tmp_path / 'coordenadas.csv'
    linhas = ['traco,x_mm,y_mm,caneta,x_robo_mm,y_robo_mm']
    for i, (x, y) in enumerate([(-50, 50), (50, 50), (50, -50), (-50, -50), (-50, 50)]):
        linhas.append(f'1,{x},{y},{0 if i == 0 else 1},{x + 278.5},{y}')
    arq.write_text('\n'.join(linhas) + '\n')
    tracos = ler_desenho_csv(P, arq)
    t, p, q, can, ok = planejar(P, tracos, P.q_home)
    assert ok and len(tracos) == 1
    assert np.isclose(can.max(), 1) and np.isclose(can[-1], 0)   # termina com a caneta levantada
    no_papel = can >= 0.99
    assert np.all(np.abs(p[no_papel, 0] - 0.2785) <= 0.0501)      # riscou só dentro do quadrado
    passo = np.hypot(*np.diff(p, axis=0).T)
    assert passo.max() <= P.v_viagem * P.dt * 1.01                 # respeita a velocidade
