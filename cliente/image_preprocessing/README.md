# Pré-processamento de imagem → CSV (folha A3)

Módulo Python para converter imagens **PNG**, **JPEG** ou **BMP** em um CSV (`id,pen,x,y`) com os pontos da trajetória da caneta numa folha A3 em centímetros, gerando também o SVG para conferência.

## Instalação

```bash
pip install -r requirements.txt
```

## Uso

```python
from preprocess import preprocessar

caminho_csv = preprocessar('desenho.png', 'saida/desenho.csv')
```

Parâmetros opcionais de `preprocessar`:
- `caminho_csv=None`: se omitido, salva como `<imagem>.csv`.
- `salvar_svg=True`: salva `<nome>.svg` em escala real A3 (cm) ao lado do CSV.
- `salvar_preview=False`: se `True`, salva também `<nome>_preview.png` (preto = riscando, vermelho = no ar).

## Formato do CSV

```csv
id,pen,x,y
0,0,5.200,10.000
1,1,6.000,10.000
2,1,6.000,11.000
```

- `id`: ordem sequencial a partir de `0`.
- `pen`: estado da caneta **durante o deslocamento até** o ponto (`0` = levantada, `1` = riscando).
- `x, y`: coordenadas na folha A3 em **cm**.

## Ajustes

Todas as constantes (tamanho A3, margem, origem/eixos do CSV, tolerância de simplificação e limite de pontos) ficam em `config.py`. Quando o grupo fechar o sistema de coordenadas da folha, basta editar a seção `Sistema de coordenadas do CSV` em `config.py`.

## Testes

```bash
pytest
```
