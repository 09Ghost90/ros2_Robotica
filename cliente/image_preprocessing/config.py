"""Constantes do pré-processamento (unidades em centímetros).

Para ajustar o sistema de coordenadas quando o grupo definir a convenção da
folha, altere apenas as constantes na seção "Sistema de coordenadas do CSV".
"""

# Folha A3 em retrato (largura x altura)
LARGURA_FOLHA_CM = 42.0
ALTURA_FOLHA_CM = 29.7
MARGEM_CM = 1.0

# Sistema de coordenadas do CSV (PROVISÓRIO)
# Referência interna da folha: (0, 0) no canto inferior esquerdo, u -> direita, v -> cima.
ORIGEM_U_CM = 0.0       # posição da origem do CSV na horizontal (ex.: LARGURA_FOLHA_CM / 2 no centro)
ORIGEM_V_CM = 0.0       # posição da origem do CSV na vertical   (ex.: ALTURA_FOLHA_CM no topo)
SINAL_X = 1.0           # 1.0 ou -1.0
SINAL_Y = 1.0           # 1.0 ou -1.0
TROCAR_XY = False       # True se o eixo x do CSV for a vertical da folha e y a horizontal

# Posição inicial da caneta no sistema do CSV
INICIO_CSV = (0.0, 0.0)
VOLTAR_AO_INICIO = True

# Vetorização e simplificação
RESOLUCAO_PX = 1600     # lado maior da imagem de trabalho após recortar o desenho
ESPESSURA_MAX_CM = 1.0  # traço mais grosso que isso (forma preenchida) vira contorno
TOLERANCIA_CM = 0.03    # Douglas-Peucker (0,3 mm)
RUIDO_MIN_CM = 0.1      # descarta manchas menores que isso
GALHO_MIN_CM = 0.15     # descarta galhos soltos do esqueleto menores que isso
JUNTAR_CM = 0.05        # continua sem levantar a caneta se o próximo traço estiver mais perto que isso

# Saída CSV
CASAS_DECIMAIS = 3
MAX_PONTOS = 50000      # limite do buffer do firmware
