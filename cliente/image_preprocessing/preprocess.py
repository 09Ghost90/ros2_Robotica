"""Pré-processamento de imagem (PNG/JPEG/BMP) -> SVG e CSV para o braço SCARA.

Uso a partir de outro módulo Python:
    from preprocess import preprocessar

    csv_path = preprocessar('caminho/da/imagem.png', 'caminho/saida.csv')

O CSV gerado tem o formato:
    id,pen,x,y
    0,0,5.200,10.000
    1,1,6.000,10.000

- id: ordem sequencial a partir de 0
- pen: estado da caneta durante o deslocamento até o ponto (0 = levantada, 1 = riscando)
- x, y: coordenadas na folha A3 em centímetros (sistema definido em config.py)
"""
import csv
from pathlib import Path

import cv2
import numpy as np

import config
from vectorize import extrair_polilinhas


# ---------------------------------------------------------------- coordenadas
def _vista_para_csv(pts):
    """Vista da folha (canto inferior esquerdo, u direita, v cima) -> sistema do CSV."""
    pts = np.atleast_2d(np.asarray(pts, dtype=float))
    du = pts[:, 0] - config.ORIGEM_U_CM
    dv = pts[:, 1] - config.ORIGEM_V_CM
    if config.TROCAR_XY:
        return np.column_stack([config.SINAL_X * dv, config.SINAL_Y * du])
    return np.column_stack([config.SINAL_X * du, config.SINAL_Y * dv])


def _csv_para_vista(x, y):
    if config.TROCAR_XY:
        return np.array([config.ORIGEM_U_CM + y / config.SINAL_Y,
                         config.ORIGEM_V_CM + x / config.SINAL_X])
    return np.array([config.ORIGEM_U_CM + x / config.SINAL_X,
                     config.ORIGEM_V_CM + y / config.SINAL_Y])


# ---------------------------------------------------------------- escala, limpeza e ordem
def _escalar_para_a3(polilinhas):
    util_l = config.LARGURA_FOLHA_CM - 2 * config.MARGEM_CM
    util_a = config.ALTURA_FOLHA_CM - 2 * config.MARGEM_CM
    todos = np.vstack(polilinhas)
    minimo, maximo = todos.min(axis=0), todos.max(axis=0)
    tam = maximo - minimo
    escalas = [u / t for u, t in zip((util_l, util_a), tam) if t > 1e-9]
    escala = min(escalas) if escalas else 1.0
    centro_px = (minimo + maximo) / 2
    centro_folha = np.array([config.LARGURA_FOLHA_CM / 2, config.ALTURA_FOLHA_CM / 2])

    saida = []
    for p in polilinhas:
        q = (p - centro_px) * escala
        q[:, 1] = -q[:, 1]                      # imagem: y para baixo; folha: v para cima
        saida.append(q + centro_folha)
    return saida


def _limpar(polilinhas, fechadas):
    saida, flags = [], []
    k = np.ones(5) / 5
    for p, f in zip(polilinhas, fechadas):
        # suavização leve para tirar a escadinha dos pixels
        if len(p) >= 7:
            if f:
                laco = p[:-1]
                est = np.vstack([laco[-2:], laco, laco[:2]])
                lisa = np.column_stack([np.convolve(est[:, i], k, mode='valid') for i in range(2)])
                p = np.vstack([lisa, lisa[:1]])
            else:
                p = p.copy()
                p[2:-2] = np.column_stack([np.convolve(p[:, i], k, mode='valid') for i in range(2)])

        # simplificação Douglas-Peucker
        if len(p) >= 3 and config.TOLERANCIA_CM > 0:
            if f:
                s = cv2.approxPolyDP(p[:-1].astype(np.float32).reshape(-1, 1, 2), config.TOLERANCIA_CM, True)
                s = s.reshape(-1, 2).astype(np.float64)
                p = np.vstack([s, s[:1]])
            else:
                s = cv2.approxPolyDP(p.astype(np.float32).reshape(-1, 1, 2), config.TOLERANCIA_CM, False)
                p = s.reshape(-1, 2).astype(np.float64)

        if len(p) > 1:
            p = p[np.r_[True, np.hypot(*np.diff(p, axis=0).T) > 1e-6]]
        saida.append(p)
        flags.append(f and len(p) > 2)
    return saida, flags


def _ordenar(polilinhas, fechadas, inicio):
    """Vizinho mais próximo: reduz o deslocamento com a caneta levantada."""
    restantes = list(range(len(polilinhas)))
    atual = inicio.copy()
    ordem = []
    while restantes:
        melhor = None
        for pos, i in enumerate(restantes):
            p = polilinhas[i]
            if fechadas[i]:
                d = np.hypot(*(p[:-1] - atual).T)
                j = int(np.argmin(d))
                cand = (d[j], pos, np.vstack([p[j:-1], p[:j + 1]]) if j else p)
            else:
                d0 = float(np.hypot(*(p[0] - atual)))
                d1 = float(np.hypot(*(p[-1] - atual)))
                cand = (d0, pos, p) if d0 <= d1 else (d1, pos, p[::-1])
            if melhor is None or cand[0] < melhor[0]:
                melhor = cand
        _, pos, traco = melhor
        ordem.append(traco)
        atual = traco[-1]
        restantes.pop(pos)
    return ordem


def _montar_sequencia(tracos, inicio):
    vista = []
    atual = inicio.copy()
    no_papel = False
    for t in tracos:
        d = float(np.hypot(*(t[0] - atual)))
        if not no_papel or d > config.JUNTAR_CM:
            vista.append((0, float(t[0][0]), float(t[0][1])))
        elif d > 1e-9:
            vista.append((1, float(t[0][0]), float(t[0][1])))
        if len(t) == 1:
            vista.append((1, float(t[0][0]), float(t[0][1])))
        for p in t[1:]:
            vista.append((1, float(p[0]), float(p[1])))
        atual, no_papel = t[-1], True
    if config.VOLTAR_AO_INICIO:
        vista.append((0, float(inicio[0]), float(inicio[1])))

    xy = _vista_para_csv([(u, v) for _, u, v in vista])
    casas = config.CASAS_DECIMAIS
    pontos_csv, vista_limpa = [], []
    for (pen, u, v), (x, y) in zip(vista, xy):
        item = (pen, round(float(x), casas) + 0.0, round(float(y), casas) + 0.0)
        if pontos_csv and item == pontos_csv[-1]:
            continue
        pontos_csv.append(item)
        vista_limpa.append((pen, u, v))

    if config.MAX_PONTOS and len(pontos_csv) > config.MAX_PONTOS:
        raise ValueError(f'{len(pontos_csv)} pontos gerados, acima do limite de {config.MAX_PONTOS}')
    return pontos_csv, vista_limpa


# ---------------------------------------------------------------- arquivos de saída
def _escrever_csv(pontos_csv, caminho):
    caminho.parent.mkdir(parents=True, exist_ok=True)
    fmt = f'.{config.CASAS_DECIMAIS}f'
    with open(caminho, 'w', newline='', encoding='utf-8') as f:
        w = csv.writer(f)
        w.writerow(('id', 'pen', 'x', 'y'))
        for i, (pen, x, y) in enumerate(pontos_csv):
            w.writerow((i, pen, format(x, fmt), format(y, fmt)))


def _escrever_svg(vista, inicio, caminho):
    l, a, m = config.LARGURA_FOLHA_CM, config.ALTURA_FOLHA_CM, config.MARGEM_CM

    def xy(p):
        return f'{p[0]:.4f},{a - p[1]:.4f}'

    risco, ar = [], []
    atual = tuple(inicio)
    ultimo_risco = None
    for pen, u, v in vista:
        prox = (u, v)
        if pen:
            risco.append(f'L{xy(prox)}' if ultimo_risco == atual else f'M{xy(atual)} L{xy(prox)}')
            ultimo_risco = prox
        else:
            ar.append(f'M{xy(atual)} L{xy(prox)}')
            ultimo_risco = None
        atual = prox

    svg = '\n'.join([
        '<?xml version="1.0" encoding="UTF-8"?>',
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{l}cm" height="{a}cm" viewBox="0 0 {l} {a}">',
        f'<rect x="0" y="0" width="{l}" height="{a}" fill="white" stroke="#888" stroke-width="0.03"/>',
        f'<rect x="{m}" y="{m}" width="{l - 2 * m}" height="{a - 2 * m}" fill="none" '
        'stroke="#bbb" stroke-width="0.02" stroke-dasharray="0.2,0.2"/>',
        f'<path id="no_ar" d="{" ".join(ar)}" fill="none" stroke="red" stroke-width="0.02" '
        'stroke-dasharray="0.15,0.1"/>',
        f'<path id="riscado" d="{" ".join(risco)}" fill="none" stroke="black" stroke-width="0.05" '
        'stroke-linecap="round" stroke-linejoin="round"/>',
        '</svg>',
    ])
    caminho.write_text(svg + '\n', encoding='utf-8')


def _escrever_preview(vista, inicio, caminho, px_por_cm=25):
    l, a, m = config.LARGURA_FOLHA_CM, config.ALTURA_FOLHA_CM, config.MARGEM_CM
    img = np.full((int(round(a * px_por_cm)), int(round(l * px_por_cm)), 3), 255, np.uint8)

    def pt(p):
        return int(round(p[0] * px_por_cm)), int(round((a - p[1]) * px_por_cm))

    cv2.rectangle(img, pt((m, a - m)), pt((l - m, m)), (210, 210, 210), 1)
    atual = tuple(inicio)
    segs = []
    for pen, u, v in vista:
        segs.append((pen, atual, (u, v)))
        atual = (u, v)
    for pen, p0, p1 in segs:
        if not pen:
            cv2.line(img, pt(p0), pt(p1), (60, 60, 230), 1, cv2.LINE_AA)
    for pen, p0, p1 in segs:
        if pen:
            cv2.line(img, pt(p0), pt(p1), (0, 0, 0), 2, cv2.LINE_AA)
    ok, dados = cv2.imencode('.png', img)
    if not ok:
        raise RuntimeError('falha ao gerar o preview')
    dados.tofile(str(caminho))


# ---------------------------------------------------------------- função principal
def preprocessar(caminho_imagem, caminho_csv=None, salvar_svg=True, salvar_preview=False) -> Path:
    """Converte uma imagem PNG/JPEG/BMP em CSV (id, pen, x, y) na folha A3.

    Devolve o Path do CSV gerado. Quando salvar_svg=True (padrão), grava também
    <nome>.svg ao lado do CSV para conferência.
    """
    imagem = Path(caminho_imagem)
    saida_csv = Path(caminho_csv) if caminho_csv else imagem.with_suffix('.csv')

    polilinhas, fechadas = extrair_polilinhas(imagem)
    polilinhas, fechadas = _limpar(_escalar_para_a3(polilinhas), fechadas)
    inicio = _csv_para_vista(*config.INICIO_CSV)
    tracos = _ordenar(polilinhas, fechadas, inicio)
    pontos_csv, vista = _montar_sequencia(tracos, inicio)

    _escrever_csv(pontos_csv, saida_csv)
    if salvar_svg:
        _escrever_svg(vista, inicio, saida_csv.with_suffix('.svg'))
    if salvar_preview:
        _escrever_preview(vista, inicio, saida_csv.with_name(saida_csv.stem + '_preview.png'))
    return saida_csv
