"""Testes do módulo de pré-processamento de imagem -> CSV."""
import csv
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

import cv2
import numpy as np
import pytest

RAIZ = Path(__file__).resolve().parent.parent
if str(RAIZ) not in sys.path:
    sys.path.insert(0, str(RAIZ))

import config  # noqa: E402
from preprocess import preprocessar  # noqa: E402


def salvar_img(caminho: Path, img: np.ndarray) -> Path:
    ok, dados = cv2.imencode(caminho.suffix, img)
    assert ok
    dados.tofile(str(caminho))
    return caminho


def ler_csv(caminho: Path):
    with open(caminho, newline='', encoding='utf-8') as f:
        leitor = csv.DictReader(f)
        return leitor.fieldnames, list(leitor)


def checar_csv(caminho: Path):
    colunas, linhas = ler_csv(caminho)
    assert colunas == ['id', 'pen', 'x', 'y']
    assert len(linhas) >= 2
    assert [int(r['id']) for r in linhas] == list(range(len(linhas)))

    pts = [(int(r['pen']), float(r['x']), float(r['y'])) for r in linhas]
    assert {p[0] for p in pts} <= {0, 1}
    assert pts[0][0] == 0
    assert any(p[0] == 1 for p in pts)
    for a, b in zip(pts, pts[1:]):
        assert a != b, f'ponto consecutivo duplicado: {a}'
    if config.VOLTAR_AO_INICIO:
        assert pts[-1][0] == 0
        assert pts[-1][1:] == pytest.approx(config.INICIO_CSV, abs=1e-3)
    return linhas


def test_retangulo_fino_centerline_e_limites_a3(tmp_path):
    img = np.full((600, 800), 255, np.uint8)
    cv2.rectangle(img, (100, 100), (500, 400), 0, 4)
    arq = salvar_img(tmp_path / 'retangulo.png', img)

    csv_path = preprocessar(arq)
    linhas = checar_csv(csv_path)
    assert len(linhas) <= 25

    riscados = [(float(r['x']), float(r['y'])) for r in linhas if int(r['pen']) == 1]
    xs = [p[0] for p in riscados]
    ys = [p[1] for p in riscados]
    m = config.MARGEM_CM
    assert min(xs) == pytest.approx(m, abs=0.05)
    assert max(xs) == pytest.approx(config.LARGURA_FOLHA_CM - m, abs=0.05)
    assert min(ys) >= m - 0.05
    assert max(ys) <= config.ALTURA_FOLHA_CM - m + 0.05
    assert (max(xs) - min(xs)) / (max(ys) - min(ys)) == pytest.approx(4 / 3, rel=0.03)
    assert (min(ys) + max(ys)) / 2 == pytest.approx(config.ALTURA_FOLHA_CM / 2, abs=0.1)


def test_circulo_preenchido_vira_contorno(tmp_path):
    img = np.full((600, 600, 3), 255, np.uint8)
    cv2.circle(img, (300, 300), 150, (0, 0, 0), -1)
    arq = salvar_img(tmp_path / 'circulo.jpg', img)

    csv_path = preprocessar(arq, salvar_svg=False)
    linhas = checar_csv(csv_path)

    riscados = np.array([(float(r['x']), float(r['y'])) for r in linhas if int(r['pen']) == 1])
    centro = np.array([config.LARGURA_FOLHA_CM / 2, config.ALTURA_FOLHA_CM / 2])
    raios = np.hypot(*(riscados - centro).T)
    raio_esperado = (config.LARGURA_FOLHA_CM - 2 * config.MARGEM_CM) / 2
    assert np.median(raios) == pytest.approx(raio_esperado, abs=0.2)
    assert raios.max() - raios.min() < 0.4


def test_png_transparente_e_caminho_com_acento(tmp_path):
    img = np.zeros((400, 400, 4), np.uint8)
    cv2.line(img, (50, 50), (350, 350), (0, 0, 0, 255), 6)
    cv2.line(img, (350, 50), (50, 350), (0, 0, 0, 255), 6)
    pasta = tmp_path / 'desenhos_robótica'
    pasta.mkdir()
    arq = salvar_img(pasta / 'x_ação.png', img)

    csv_path = preprocessar(arq, salvar_preview=True)
    checar_csv(csv_path)
    assert csv_path.with_suffix('.svg').is_file()
    assert csv_path.with_name(csv_path.stem + '_preview.png').is_file()


def test_fundo_escuro_e_bmp_com_dois_tracos(tmp_path):
    img = np.zeros((500, 500), np.uint8)
    cv2.rectangle(img, (40, 40), (160, 160), 255, 4)
    cv2.rectangle(img, (320, 320), (460, 460), 255, 4)
    arq = salvar_img(tmp_path / 'dois.bmp', img)

    csv_path = preprocessar(arq, salvar_svg=False)
    linhas = checar_csv(csv_path)
    # 2 idas para os quadrados + 1 retorno ao início
    assert sum(int(r['pen']) == 0 for r in linhas) == 3


def test_svg_valido(tmp_path):
    img = np.full((400, 400), 255, np.uint8)
    cv2.circle(img, (200, 200), 120, 0, 5)
    arq = salvar_img(tmp_path / 'anel.png', img)

    csv_path = preprocessar(arq)
    raiz = ET.parse(csv_path.with_suffix('.svg')).getroot()
    assert raiz.tag.endswith('svg')
    assert {'riscado', 'no_ar'} <= {el.attrib.get('id') for el in raiz.iter()}


def test_sistema_de_coordenadas_via_config(tmp_path, monkeypatch):
    img = np.full((400, 400), 255, np.uint8)
    cv2.rectangle(img, (60, 60), (340, 340), 0, 5)
    arq = salvar_img(tmp_path / 'centro.png', img)

    monkeypatch.setattr(config, 'ORIGEM_U_CM', config.LARGURA_FOLHA_CM / 2)
    monkeypatch.setattr(config, 'ORIGEM_V_CM', config.ALTURA_FOLHA_CM / 2)
    monkeypatch.setattr(config, 'VOLTAR_AO_INICIO', False)

    csv_path = preprocessar(arq, salvar_svg=False)
    linhas = checar_csv(csv_path)
    xs = [float(r['x']) for r in linhas]
    ys = [float(r['y']) for r in linhas]
    assert min(xs) < 0 < max(xs)
    assert min(ys) < 0 < max(ys)
    assert (min(xs) + max(xs)) / 2 == pytest.approx(0.0, abs=0.1)
    assert (min(ys) + max(ys)) / 2 == pytest.approx(0.0, abs=0.1)


def test_erros_de_entrada(tmp_path, monkeypatch):
    invalido = tmp_path / 'foto.gif'
    invalido.write_bytes(b'GIF89a')
    with pytest.raises(ValueError, match='formato'):
        preprocessar(invalido)

    with pytest.raises(FileNotFoundError):
        preprocessar(tmp_path / 'nao_existe.png')

    branca = salvar_img(tmp_path / 'branca.png', np.full((200, 200), 255, np.uint8))
    with pytest.raises(ValueError, match='lisa|branco'):
        preprocessar(branca)

    circ = salvar_img(tmp_path / 'circ.png', cv2.circle(np.full((400, 400), 255, np.uint8), (200, 200), 150, 0, -1))
    monkeypatch.setattr(config, 'MAX_PONTOS', 5)
    with pytest.raises(ValueError, match='limite'):
        preprocessar(circ, salvar_svg=False)
