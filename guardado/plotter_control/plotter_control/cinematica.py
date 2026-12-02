"""Cinemática e trajetória do plotter SCARA 2R.

Passado de ../../simulacao/plotter_interativo.m (funções parametros, direta,
inversa, perfil e trajetoria). Não usa ROS: dá para testar com python puro.
Se mudar algo aqui, mude também na simulação (e vice-versa).

Unidades: metros, segundos e GRAUS (como no MATLAB). O nó ROS converte para radianos.
"""
import argparse
import csv
from dataclasses import dataclass, field

import numpy as np


@dataclass
class Parametros:
    # braço e folha (do CAD)
    L1: float = 0.30                  # ombro -> cotovelo [m]
    L2: float = 0.20                  # cotovelo -> ponta da caneta [m]
    q1_lim: tuple = (-135.0, 135.0)   # limites do ombro [graus]
    q2_lim: tuple = (-150.0, 165.0)   # limites do cotovelo [graus]
    folha: tuple = (0.13, 0.427, -0.21, 0.21)   # A3 [xmin xmax ymin ymax] [m]
    # movimento
    v_desenho: float = 0.03           # caneta riscando [m/s]
    v_viagem: float = 0.06            # caneta no ar [m/s]
    acel: float = 0.3                 # aceleração máxima da caneta [m/s^2]
    servo_tempo: float = 0.25         # MG90S: descer/subir a caneta [s]
    dt: float = 0.02                  # intervalo entre referências [s] (50 Hz)
    q_home: tuple = field(default=(-20.0, 80.0))  # posição inicial [graus]


def direta(P, q):
    """Ângulos [graus] (N x 2) -> ponta da caneta (x, y) [m]."""
    q = np.atleast_2d(np.asarray(q, dtype=float))
    q1, q2 = np.radians(q[:, 0]), np.radians(q[:, 1])
    x = P.L1 * np.cos(q1) + P.L2 * np.cos(q1 + q2)
    y = P.L1 * np.sin(q1) + P.L2 * np.sin(q1 + q2)
    return x, y


def inversa(P, x, y, lado=1):
    """Ponta da caneta (x, y) [m] -> (q1, q2) [graus] e ok.

    lado = +1 ou -1: para que lado o cotovelo dobra (sinal de q2). Com +1 a A3
    inteira fica alcançável. ok = False se fora do alcance ou dos limites.
    """
    c2 = (x * x + y * y - P.L1 ** 2 - P.L2 ** 2) / (2 * P.L1 * P.L2)   # lei dos cossenos
    ok = abs(c2) <= 1
    q2 = lado * np.degrees(np.arccos(np.clip(c2, -1.0, 1.0)))
    q1 = np.degrees(np.arctan2(y, x)
                    - np.arctan2(P.L2 * np.sin(np.radians(q2)), P.L1 + P.L2 * np.cos(np.radians(q2))))
    q1 = (q1 + 180.0) % 360.0 - 180.0
    ok = ok & (q1 >= P.q1_lim[0]) & (q1 <= P.q1_lim[1]) & (q2 >= P.q2_lim[0]) & (q2 <= P.q2_lim[1])
    return np.column_stack([np.atleast_1d(q1), np.atleast_1d(q2)]), np.atleast_1d(ok)


def perfil(poli, v, a, dt):
    """Pontos da polilinha a cada dt, com velocidade até v e aceleração até a,
    parando no começo, no fim e em cada canto vivo (mais de 30 graus)."""
    poli = np.asarray(poli, dtype=float)
    d = np.hypot(*np.diff(poli, axis=0).T)
    poli = poli[np.r_[True, d > 1e-9]]                    # tira pontos repetidos
    if len(poli) < 2:
        return np.zeros((0, 2))
    seg = np.diff(poli, axis=0)
    L = np.hypot(seg[:, 0], seg[:, 1])
    sv = np.r_[0.0, np.cumsum(L)]                         # distância até cada vértice
    u = seg / L[:, None]                                  # direção de cada segmento
    canto = np.sum(u[:-1] * u[1:], axis=1) < np.cos(np.radians(30))
    paradas = sv[np.r_[True, canto, True]]
    # velocidade em cada ponto: v = sqrt(2*a*d), d = distância até a parada mais próxima
    s = np.linspace(0.0, sv[-1], int(np.ceil(sv[-1] / (v * dt / 4))) + 2)
    vel = np.minimum(v, np.sqrt(2 * a * np.min(np.abs(s[:, None] - paradas[None, :]), axis=1)))
    vel = np.maximum(vel, 1e-3 * v)
    t = np.r_[0.0, np.cumsum(2 * np.diff(s) / (vel[:-1] + vel[1:]))]   # tempo até cada ponto
    tq = np.r_[np.arange(dt, t[-1], dt), t[-1]]           # instantes de amostragem
    sq = np.interp(tq, t, s)
    return np.column_stack([np.interp(sq, sv, poli[:, 0]), np.interp(sq, sv, poli[:, 1])])


def trajetoria(P, tracos, inicio):
    """Caminho da caneta a cada P.dt. Para cada traço: viagem com a caneta
    levantada, servo desce, traço, servo sobe.
    Devolve p (N x 2) [m] e can (N) de 0 (levantada) a 1 (no papel)."""
    n_servo = int(round(P.servo_tempo / P.dt))
    rampa = np.arange(1, n_servo + 1) / n_servo
    atual = np.asarray(inicio, dtype=float)
    p = [atual[None, :]]
    can = [np.zeros(1)]
    for tr in tracos:
        tr = np.asarray(tr, dtype=float)
        viagem = perfil(np.vstack([atual, tr[0]]), P.v_viagem, P.acel, P.dt)
        traco = perfil(tr, P.v_desenho, P.acel, P.dt)
        p += [viagem, np.tile(tr[0], (n_servo, 1)), traco, np.tile(tr[-1], (n_servo, 1))]
        can += [np.zeros(len(viagem)), rampa, np.ones(len(traco)), 1 - rampa]
        atual = tr[-1]
    return np.vstack(p), np.concatenate(can)


def ler_desenho_csv(P, arquivo):
    """Lê o coordenadas.csv do software de desenho -> lista de traços em metros
    (colunas x_robo_mm e y_robo_mm). Gera ValueError se o arquivo for inválido
    ou tiver pontos fora da folha."""
    tracos, ordem = {}, []
    with open(arquivo, newline='', encoding='utf-8') as f:
        leitor = csv.DictReader(f)
        if not leitor.fieldnames or 'x_robo_mm' not in leitor.fieldnames:
            raise ValueError('CSV inválido: use o arquivo do software de desenho')
        for linha in leitor:
            k = int(float(linha['traco']))
            if k not in tracos:
                tracos[k] = []
                ordem.append(k)
            tracos[k].append((float(linha['x_robo_mm']) / 1000, float(linha['y_robo_mm']) / 1000))
    if not ordem:
        raise ValueError('o desenho está vazio')
    pts = np.vstack([tracos[k] for k in ordem])
    xmin, xmax, ymin, ymax = P.folha
    tol = 1e-6
    fora = ((pts[:, 0] < xmin - tol) | (pts[:, 0] > xmax + tol)
            | (pts[:, 1] < ymin - tol) | (pts[:, 1] > ymax + tol))
    if fora.any():
        raise ValueError(f'{int(fora.sum())} pontos estão fora da folha A3')
    return [np.array(tracos[k]) for k in ordem]


def planejar(P, tracos, q_inicial):
    """Desenho -> referências. Devolve t [s], p [m], q [graus], can e ok (todos alcançáveis?)."""
    x0, y0 = direta(P, q_inicial)
    p, can = trajetoria(P, tracos, [x0[0], y0[0]])
    lado = 1 if q_inicial[1] >= 0 else -1
    q, ok = inversa(P, p[:, 0], p[:, 1], lado)
    t = np.arange(len(p)) * P.dt
    return t, p, q, can, bool(ok.all())


def main():
    """exportar_juntas: coordenadas.csv -> juntas.csv (mesmo formato da simulação)."""
    ap = argparse.ArgumentParser(description=main.__doc__)
    ap.add_argument('coordenadas')
    ap.add_argument('saida', nargs='?', default='juntas.csv')
    ap.add_argument('--dt', type=float, default=Parametros.dt, help='intervalo [s] (MATLAB usa 0.005)')
    a = ap.parse_args()
    P = Parametros(dt=a.dt)
    t, p, q, can, ok = planejar(P, ler_desenho_csv(P, a.coordenadas), P.q_home)
    with open(a.saida, 'w', encoding='utf-8') as f:
        f.write('t_s,x_mm,y_mm,q1_graus,q2_graus,caneta\n')
        for i in range(len(t)):
            f.write(f'{t[i]:.3f},{1000*p[i,0]:.2f},{1000*p[i,1]:.2f},{q[i,0]:.3f},{q[i,1]:.3f},{can[i]:.2f}\n')
    print(f'{len(t)} referências, {t[-1]:.1f} s, todas alcançáveis: {ok} -> {a.saida}')


if __name__ == '__main__':
    main()
