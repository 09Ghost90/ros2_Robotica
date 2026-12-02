"""Imagem (PNG/JPEG/BMP) -> polilinhas em pixels.

Carrega em tons de cinza (transparência vira branco), binariza com Otsu,
recorta o desenho e extrai os traços no modo híbrido:
- linhas finas -> centerline (esqueleto)
- regiões grossas / preenchidas -> contorno
"""
from pathlib import Path

import cv2
import numpy as np
from skimage.morphology import skeletonize

import config

EXTENSOES = ('.png', '.jpg', '.jpeg', '.bmp')
_ORTOGONAIS = ((-1, 0), (1, 0), (0, -1), (0, 1))
_DIAGONAIS = ((-1, -1), (-1, 1), (1, -1), (1, 1))


def carregar_cinza(caminho):
    caminho = Path(caminho)
    if caminho.suffix.lower() not in EXTENSOES:
        raise ValueError(f'formato não suportado: {caminho.suffix!r} (use {", ".join(EXTENSOES)})')
    if not caminho.is_file():
        raise FileNotFoundError(f'imagem não encontrada: {caminho}')

    # np.fromfile + imdecode funciona com acentos no caminho no Windows
    img = cv2.imdecode(np.fromfile(str(caminho), dtype=np.uint8), cv2.IMREAD_UNCHANGED)
    if img is None:
        raise ValueError(f'não foi possível ler a imagem: {caminho}')
    if img.dtype == np.uint16:
        img = (img / 257).astype(np.uint8)
    elif img.dtype != np.uint8:
        img = cv2.normalize(img, None, 0, 255, cv2.NORM_MINMAX).astype(np.uint8)

    if img.ndim == 2:
        return img
    if img.shape[2] == 4:
        cinza = cv2.cvtColor(img[:, :, :3], cv2.COLOR_BGR2GRAY).astype(np.float32)
        alfa = img[:, :, 3].astype(np.float32) / 255.0
        return np.round(cinza * alfa + 255.0 * (1.0 - alfa)).astype(np.uint8)
    return cv2.cvtColor(img[:, :, :3], cv2.COLOR_BGR2GRAY)


def _binarizar(cinza, inverter):
    if int(cinza.max()) - int(cinza.min()) < 10:
        return np.zeros(cinza.shape, dtype=bool)
    suave = cv2.GaussianBlur(cinza, (3, 3), 0)
    limiar, _ = cv2.threshold(suave, 0, 255, cv2.THRESH_BINARY + cv2.THRESH_OTSU)
    return suave > limiar if inverter else suave <= limiar


def _preparar_mascara(cinza):
    suave = cv2.GaussianBlur(cinza, (3, 3), 0)
    limiar, _ = cv2.threshold(suave, 0, 255, cv2.THRESH_BINARY + cv2.THRESH_OTSU)
    borda = np.concatenate([suave[0], suave[-1], suave[:, 0], suave[:, -1]])
    inverter = float(np.median(borda)) <= limiar

    mascara = _binarizar(cinza, inverter)
    if not mascara.any():
        raise ValueError('a imagem não tem nenhum traço (está lisa ou em branco)')

    linhas = np.flatnonzero(mascara.any(axis=1))
    colunas = np.flatnonzero(mascara.any(axis=0))
    l0, l1 = max(linhas[0] - 2, 0), min(linhas[-1] + 3, cinza.shape[0])
    c0, c1 = max(colunas[0] - 2, 0), min(colunas[-1] + 3, cinza.shape[1])
    recorte = cinza[l0:l1, c0:c1]

    fator = config.RESOLUCAO_PX / max(recorte.shape)
    if fator > 1:
        recorte = cv2.resize(recorte, None, fx=fator, fy=fator, interpolation=cv2.INTER_LINEAR)
        recorte = cv2.GaussianBlur(recorte, (0, 0), 0.5 * fator)
    else:
        recorte = cv2.resize(recorte, None, fx=fator, fy=fator, interpolation=cv2.INTER_AREA)

    mascara = _binarizar(recorte, inverter)
    return cv2.morphologyEx(mascara.astype(np.uint8), cv2.MORPH_CLOSE, np.ones((3, 3), np.uint8)) > 0


def _tracar_esqueleto(esq):
    p = np.pad(esq, 1)
    lin, col = np.nonzero(p)
    indice = -np.ones(p.shape, dtype=np.int64)
    indice[lin, col] = np.arange(len(lin))
    adj = [[] for _ in range(len(lin))]

    for dl, dc in _ORTOGONAIS:
        viz = indice[lin + dl, col + dc]
        for i in np.flatnonzero(viz >= 0):
            adj[i].append(int(viz[i]))
    for dl, dc in _DIAGONAIS:
        viz = indice[lin + dl, col + dc]
        atalho = p[lin + dl, col] | p[lin, col + dc]
        for i in np.flatnonzero((viz >= 0) & ~atalho):
            adj[i].append(int(viz[i]))

    coords = np.column_stack([lin - 1, col - 1])
    grau = np.array([len(a) for a in adj])
    visitada = set()
    caminhos = []

    def aresta(a, b):
        return (a, b) if a < b else (b, a)

    def percorre(inicio, seguinte):
        caminho = [inicio, seguinte]
        visitada.add(aresta(inicio, seguinte))
        anterior, atual = inicio, seguinte
        while grau[atual] == 2:
            prox = adj[atual][0] if adj[atual][0] != anterior else adj[atual][1]
            if aresta(atual, prox) in visitada:
                break
            visitada.add(aresta(atual, prox))
            caminho.append(prox)
            anterior, atual = atual, prox
        return caminho

    for no in np.flatnonzero(grau != 2):
        if grau[no] == 0:
            caminhos.append(([int(no)], False))
            continue
        for viz in adj[no]:
            if aresta(no, viz) not in visitada:
                caminhos.append((percorre(int(no), viz), False))

    for i in np.flatnonzero(grau == 2):
        for viz in adj[i]:
            if aresta(i, viz) not in visitada:
                caminho = percorre(int(i), viz)
                caminhos.append((caminho, caminho[0] == caminho[-1]))

    return caminhos, coords, grau


def _extrair_centerlines(esq, galho_min_px):
    caminhos, coords, grau = _tracar_esqueleto(esq)
    polilinhas, fechadas = [], []
    for caminho, fechado in caminhos:
        fechado = fechado or (len(caminho) > 2 and caminho[0] == caminho[-1])
        pts = coords[caminho][:, ::-1].astype(np.float64) + 0.5
        comp = float(np.sum(np.hypot(*np.diff(pts, axis=0).T))) if len(pts) > 1 else 0.0
        g0, g1 = grau[caminho[0]], grau[caminho[-1]]
        if g0 >= 3 and g1 >= 3 and comp <= 2.5:
            continue                                        # micro-aresta interna de junção 2x2
        if (g0 == 1 or g1 == 1) and (g0 >= 3 or g1 >= 3) and comp < galho_min_px:
            continue                                        # galho curto de rebarba
        polilinhas.append(pts)
        fechadas.append(fechado)
    return polilinhas, fechadas


def _extrair_contornos(mascara, ruido_px):
    achados, _ = cv2.findContours(mascara.astype(np.uint8), cv2.RETR_CCOMP, cv2.CHAIN_APPROX_NONE)
    polilinhas = []
    for c in achados:
        pts = c[:, 0, :].astype(np.float64) + 0.5
        if np.ptp(pts, axis=0).max() + 1 < ruido_px:
            continue
        polilinhas.append(np.vstack([pts, pts[:1]]))
    return polilinhas, [True] * len(polilinhas)


def extrair_polilinhas(caminho_imagem):
    """Lê a imagem e devolve (polilinhas, fechadas) em pixels da imagem de trabalho."""
    mascara = _preparar_mascara(carregar_cinza(caminho_imagem))
    altura, largura = mascara.shape

    util_l = config.LARGURA_FOLHA_CM - 2 * config.MARGEM_CM
    util_a = config.ALTURA_FOLHA_CM - 2 * config.MARGEM_CM
    escala = min(util_l / largura, util_a / altura)
    ruido_px = config.RUIDO_MIN_CM / escala
    espessura_max_px = config.ESPESSURA_MAX_CM / escala
    galho_min_px = config.GALHO_MIN_CM / escala

    n, rotulos, stats, _ = cv2.connectedComponentsWithStats(mascara.astype(np.uint8), connectivity=8)
    valida = np.zeros(n, dtype=bool)
    valida[1:] = np.maximum(stats[1:, cv2.CC_STAT_WIDTH], stats[1:, cv2.CC_STAT_HEIGHT]) >= ruido_px

    esq = skeletonize(mascara)
    dist = cv2.distanceTransform(mascara.astype(np.uint8), cv2.DIST_L2, 5)
    grossa = np.zeros(n, dtype=bool)
    rot_esq, dist_esq = rotulos[esq], dist[esq]
    for k in np.flatnonzero(valida):
        d = dist_esq[rot_esq == k]
        if len(d) and 2.0 * float(np.median(d)) > espessura_max_px:
            grossa[k] = True

    polilinhas, fechadas = [], []
    mascara_fina = valida[rotulos] & ~grossa[rotulos]
    mascara_grossa = valida[rotulos] & grossa[rotulos]
    if mascara_fina.any():
        p, f = _extrair_centerlines(esq & mascara_fina, galho_min_px)
        polilinhas += p
        fechadas += f
    if mascara_grossa.any():
        p, f = _extrair_contornos(mascara_grossa, ruido_px)
        polilinhas += p
        fechadas += f

    if not polilinhas:
        raise ValueError('nenhum traço encontrado na imagem')
    return polilinhas, fechadas
