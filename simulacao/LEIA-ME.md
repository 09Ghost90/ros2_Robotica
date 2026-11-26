# Simulação do braço plotter (MATLAB)

Braço SCARA de 2 elos desenhando numa folha A3. O zip tem só três coisas:

| Item | O que é |
|---|---|
| `plotter_interativo.m` | todo o código da simulação, num arquivo só |
| `meshes/` | as peças 3D do Plotter.step (não precisa mexer) |
| `LEIA-ME.md` | este texto |

## Como rodar (vale também para o MATLAB Online)
1. Envie o `plotter_matlab.zip` inteiro, sem extrair, para a pasta do MATLAB (no MATLAB Online:
   aba Files, botão Upload).
2. Na Command Window, extraia e entre na pasta (se o navegador renomear o arquivo, por exemplo
   para `plotter_matlab (1).zip`, use o nome que aparece no `ls`):
   ```
   unzip('plotter_matlab.zip', 'plotter'); cd plotter
   ```
3. Rode `plotter_interativo`. Só precisa do MATLAB, sem nenhum toolbox.

## O que dá para fazer
- Clicar e arrastar na folha para mover a caneta, ou mover o ombro e o cotovelo pelos sliders.
- "Caneta abaixada": o servo leva 0,25 s para descer os 14 mm e a caneta risca a folha.
  Ela só risca dentro da A3: fora da folha não abaixa, e se sair da folha levanta sozinha.
- "Desenhar": o robô desenha a forma escolhida simulando o robô real (velocidade e aceleração
  da caneta, servo, motores com controle e encoder). No fim aparece quanto tempo o desenho
  leva no robô real e o erro máximo da caneta (cerca de 0,5 a 0,6 mm).
  "Animação" escolhe a rapidez da reprodução (1x = tempo real).
- "Mostrar medidas" desenha as cotas do braço e da folha no 3D.
- Forma "Desenho da tela": desenha o que está no software de desenho. Ele grava sozinho
  `../desenho/coordenadas.csv` (rode `python3 ../desenho/servidor.py`). A simulação calcula a
  trajetória, a cinemática inversa e os motores, e desenha na folha.
- "Salvar ângulos": grava o `juntas.csv` do último desenho, com uma linha a cada 5 ms
  (`t_s, x_mm, y_mm, q1_graus, q2_graus, caneta, pulsos_m1, pulsos_m2`). É a referência para os motores.
- Botões 3D / Topo / Lado e "Girar câmera" mudam a vista.

## Medidas usadas (do CAD)
- Elo 1: 30 cm de eixo a eixo (25 cm ficam para fora da base). Elo 2: 20 cm até a caneta.
- Alcance de 10 a 50 cm a partir do eixo do ombro. Limites: ombro ±135°, cotovelo de −150° a 165°.
- Redução 3:1 nas duas juntas (polias GT2 20T -> 60T). O motor 2 fica em cima do elo 1.
- Folha A3 (297 x 420 mm) na mesa, de 13 a 42,7 cm à frente do ombro, 21 cm para cada lado.
- A ponta da caneta fica 14 mm acima da folha quando levantada.

## Onde mexer no código
O `plotter_interativo.m` é dividido em 8 seções, na ordem:

| Seção | O que tem | Quando mexer |
|---|---|---|
| 1. Parâmetros | medidas do braço e da folha, velocidades, motor, encoder | mudar qualquer número do robô |
| 2. Cena 3D | mesa, folha, peças do CAD, cotas | mudar o visual |
| 3. Painel | botões, sliders e menus | acrescentar ou tirar um controle |
| 4. Cinemática | `direta` (ângulos -> posição) e `inversa` (posição -> ângulos) | - |
| 5. Atualização da tela | `atualiza` posiciona as peças e escreve os textos | - |
| 6. Botões e mouse | o que cada botão faz (`cb_...`) | mudar o comportamento de um botão |
| 7. Desenho automático | formas, caminho da caneta e simulação dos motores | criar uma forma nova |
| 8. Auxiliares | matrizes de rotação, leitura das peças | - |

Para criar uma forma nova: acrescente um `case` em `forma_tracos` (seção 7) com a lista de
pontos e o nome dela no menu "Forma" em `cria_painel` (seção 3), na mesma posição.

Motor JGB37-520: 107 rpm sem carga, 85 rpm com carga (usado), 1,2 kgf.cm. A redução interna (1:56)
e a constante de tempo são estimativas: confira na seção 1.

## Outras versões
As versões em Simulink e Simscape Multibody e os scripts de análise ficaram num zip separado,
o `plotter_extras.zip`. Não são necessárias para rodar esta simulação.
