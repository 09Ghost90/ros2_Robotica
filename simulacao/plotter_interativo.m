function plotter_interativo()
% PLOTTER_INTERATIVO  Simulação 3D interativa do braço plotter (SCARA de 2 elos).
%   Rode  plotter_interativo  com a pasta meshes/ ao lado deste arquivo.
%   Só precisa do MATLAB, sem toolboxes.
%
%   Como usar:
%     - Clique e arraste na folha para mover a caneta
%     - Os sliders movem o ombro (q1) e o cotovelo (q2)
%     - "Caneta abaixada" risca a folha (só dentro da A3)
%     - "Desenhar" faz o robô desenhar a forma escolhida simulando os motores,
%       o encoder e o servo, e mostra o tempo e o erro da caneta
%     - "Mostrar medidas" desenha as cotas do braço e da folha
%     - Forma "Desenho da tela": desenha o que está no software de desenho
%       (lê ../desenho/coordenadas.csv, que o software atualiza sozinho)
%     - "Salvar ângulos" grava o juntas.csv do último desenho (tempo, ângulos das
%       juntas, caneta e pulsos dos encoders), que é o que vai para o robô
%
%   Mapa do arquivo:
%     1. Parâmetros           medidas do braço, da folha e dos motores (mude aqui)
%     2. Cena 3D              mesa, folha e peças do CAD
%     3. Painel               botões e sliders
%     4. Cinemática           direta e inversa
%     5. Atualização da tela  posiciona as peças, tinta e textos
%     6. Botões e mouse
%     7. Desenho automático   caminho da caneta + motores do robô real
%     8. Auxiliares

S = parametros();
fig = figure('Name', 'Braço plotter - simulação interativa', 'NumberTitle', 'off', ...
    'Color', [0.10 0.11 0.13], 'MenuBar', 'none', 'ToolBar', 'figure', ...
    'Units', 'normalized', 'Position', [0.08 0.08 0.84 0.82]);
S = cria_cena(S, fig);
S = cria_painel(S, fig);
set(fig, 'WindowButtonDownFcn', @cb_mouse_down, 'WindowButtonMotionFcn', @cb_mouse_move, ...
         'WindowButtonUpFcn', @cb_mouse_up);
atualiza(fig, S);
end

% =====================================================================
%  1. Parâmetros
% =====================================================================
function S = parametros()
% --- braço e folha (do CAD) ---
S.L1 = 0.30;                         % elo 1: do eixo do ombro ao eixo do cotovelo [m]
S.L2 = 0.20;                         % elo 2: do cotovelo à ponta da caneta [m]
S.q1_lim = [-135 135];               % limites do ombro [graus]
S.q2_lim = [-150 165];               % limites do cotovelo [graus]
S.reducao = 3;                       % polias GT2 20T -> 60T nas duas juntas
S.curso = 0.014;                     % quanto o servo abaixa a caneta [m]
S.folha = [0.13 0.427 -0.21 0.21];   % folha A3 [xmin xmax ymin ymax] [m] (297 x 420 mm)
% --- robô real (usados no "Desenhar") ---
S.v_desenho   = 0.03;                % velocidade da caneta desenhando [m/s]
S.v_viagem    = 0.06;                % velocidade com a caneta levantada [m/s]
S.acel        = 0.3;                 % aceleração máxima da caneta [m/s^2]
S.servo_tempo = 0.25;                % MG90S: tempo para descer/subir a caneta [s]
S.motor_rpm   = 85;                  % JGB37-520: 107 rpm sem carga, ~85 rpm com carga (saída da caixa)
S.motor_torque = 1.2;                % torque com carga na saída da caixa [kgf.cm] (x3 na junta)
S.motor_tau   = 0.04;                % constante de tempo do motor [s]
S.Kp          = 25;                  % ganho do controle de posição [1/s]
S.caixa       = 56;                  % redução interna do motor (107 rpm ~ 1:56) - CONFIRMAR na etiqueta
S.cpr         = 11*4*S.caixa;        % pulsos do encoder por volta na saída da caixa (11 ppr, x4)
S.dt          = 0.005;               % passo da simulação do controle [s]
% --- estado da simulação ---
S.q = [-20 80];                      % ângulos das juntas [graus]
S.caneta = false;                    % caneta mandada para baixo?
S.altura = 0;                        % posição do servo: 0 = levantada ... 1 = no papel
S.tx = []; S.ty = []; S.ult = [];    % tinta já riscada e último ponto da caneta
S.desenhando = false; S.parar = false; S.arrastando = false;
S.aviso = '';
S.ultimo = [];                       % último desenho calculado (para "Salvar ângulos")
end

% =====================================================================
%  2. Cena 3D
% =====================================================================
function S = cria_cena(S, fig)
ax = axes('Parent', fig, 'Position', [0.01 0.02 0.72 0.96], 'Color', get(fig, 'Color'), ...
          'XColor', 'none', 'YColor', 'none', 'ZColor', 'none');
hold(ax, 'on'); axis(ax, 'equal'); axis(ax, 'vis3d');
xlim(ax, [-0.18 0.54]); ylim(ax, [-0.52 0.52]); zlim(ax, [-0.03 0.30]);
view(ax, 40, 28);
S.ax = ax;

% mesa, folha A3 e círculo do alcance máximo
f = S.folha;
caixa(ax, [-0.18 0.54], [-0.52 0.52], [-0.012 -0.002], [0.30 0.24 0.19]);
caixa(ax, f(1:2), f(3:4), [-0.002 0], [0.98 0.98 0.96]);
a = linspace(-2.2, 2.2, 120);  R = S.L1 + S.L2;
plot3(ax, R*cos(a), R*sin(a), 0*a + 0.0005, '--', 'Color', [0.95 0.75 0.4]);

% Peças do CAD. Cada corpo é um grupo (hgtransform): para mover o corpo inteiro basta
% mudar a matriz do grupo. O arquivo meshes/<corpo>_<cor>.stl entra no grupo <corpo>.
pasta = fullfile(fileparts(mfilename('fullpath')), 'meshes');
arquivos = dir(fullfile(pasta, '*.stl'));
if isempty(arquivos)
    close(fig);
    error('Não achei as peças do CAD. A pasta "meshes" tem que ficar junto do plotter_interativo.m.');
end
cores = struct('base', [0.78 0.80 0.83], 'motor', [0.20 0.20 0.22], 'aco', [0.72 0.73 0.75], ...
    'polia20', [0.86 0.87 0.89], 'elo', [0.95 0.48 0.10], 'polia60', [0.50 0.56 0.85], ...
    'parafuso', [0.30 0.30 0.32], 'servo', [0.10 0.30 0.80], 'chifre', [0.95 0.95 0.95], ...
    'caneta', [0.10 0.30 0.90]);
for corpo = {'base', 'elo1', 'elo2', 'caneta', 'polia_m1', 'polia_m2'}
    S.g.(corpo{1}) = hgtransform('Parent', ax);
end
for k = 1:numel(arquivos)
    nome = arquivos(k).name(1:end-4);                  % ex.: 'elo1_motor'
    sep = find(nome == '_', 1, 'last');
    corpo = nome(1:sep-1);  cor = nome(sep+1:end);
    [F, V] = ler_stl(fullfile(pasta, arquivos(k).name));
    alfa = 1 - 0.65*strcmp(cor, 'base');               % a caixa da base é translúcida
    patch('Parent', S.g.(corpo), 'Faces', F, 'Vertices', V, 'FaceColor', cores.(cor), ...
          'EdgeColor', 'none', 'FaceAlpha', alfa);
end
% correias (não estão no CAD): motor 1 -> ombro, na base; motor 2 -> cotovelo, no elo 1
correia = {'Color', [0.05 0.05 0.05], 'LineWidth', 2.5};
line([-0.080 0 NaN -0.080 0], [0.0064 0.0191 NaN -0.0064 -0.0191], 0.125*[1 1 NaN 1 1], ...
     'Parent', S.g.base, correia{:});
line([0.006 S.L1 NaN 0.006 S.L1], [0.0064 0.0191 NaN -0.0064 -0.0191], 0.1695*[1 1 NaN 1 1], ...
     'Parent', S.g.elo1, correia{:});

% tinta, marcador do mouse, cotas e luz
S.tinta = plot3(ax, NaN, NaN, NaN, '-', 'Color', [0.12 0.35 0.95], 'LineWidth', 2);
S.alvo = plot3(ax, NaN, NaN, NaN, 'o', 'MarkerSize', 10, 'Color', [1 0.85 0.2], 'LineWidth', 1.5);
S.med = cria_medidas(ax, S);
light('Parent', ax, 'Position', [ 0.6 -0.6 1.0], 'Style', 'infinite');
light('Parent', ax, 'Position', [-0.8  0.5 0.6], 'Style', 'infinite', 'Color', [0.45 0.45 0.5]);
lighting(ax, 'gouraud'); material(ax, 'dull');
end

function M = cria_medidas(ax, S)
% Cotas da folha e do braço (botão "Mostrar medidas"), criadas invisíveis.
cor = [1.00 0.85 0.30]; f = S.folha; z = 0.002;
li = {'Parent', ax, 'Color', cor, 'LineWidth', 1};
tx = {'Parent', ax, 'Color', cor, 'FontSize', 9, 'FontWeight', 'bold', ...
      'HorizontalAlignment', 'center'};
caixa_txt = {'BackgroundColor', [0.10 0.11 0.13], 'EdgeColor', cor, 'Margin', 2};
yc = f(4) + 0.03; xc = f(2) + 0.03;
M.fixas = [line([f(1) f(1) f(2) f(2)], [f(4) yc yc f(4)], [z z z z], li{:}), ...
     text(mean(f(1:2)), yc + 0.025, z, sprintf('%.0f mm', 1000*(f(2) - f(1))), tx{:}), ...
     line([f(2) xc xc f(2)], [f(3) f(3) f(4) f(4)], [z z z z], li{:}), ...
     text(xc + 0.035, 0, z, sprintf('%.0f mm', 1000*(f(4) - f(3))), tx{:}), ...
     line([0 f(1)], [0 0], [z z], li{:}, 'LineStyle', '--'), ...
     text(f(1)/2 + 0.01, -0.03, z, sprintf('%.0f mm', 1000*f(1)), tx{:}), ...
     text((S.L1 + S.L2)*cosd(-48), (S.L1 + S.L2)*sind(-48) - 0.035, z, ...
          sprintf('alcance %.0f mm', 1000*(S.L1 + S.L2)), tx{:})];
% cotas do braço, de eixo a eixo (acompanham o movimento em atualiza_medidas)
M.z = 0.27;                                    % altura delas, acima dos motores
M.eixos = line(NaN, NaN, NaN, li{:}, 'LineStyle', ':');
M.L = line(NaN, NaN, NaN, li{:}, 'LineWidth', 1.5, 'Marker', 'o', 'MarkerSize', 4);
M.t1 = text(0, 0, M.z, sprintf('L1 = %.0f mm', 1000*S.L1), tx{:}, caixa_txt{:});
M.t2 = text(0, 0, M.z, sprintf('L2 = %.0f mm', 1000*S.L2), tx{:}, caixa_txt{:});
M.todas = [M.fixas, M.eixos, M.L, M.t1, M.t2];
set(M.todas, 'Visible', 'off');
end

% =====================================================================
%  3. Painel
% =====================================================================
function S = cria_painel(S, fig)
fundo = [0.15 0.16 0.19]; cinza = [0.30 0.32 0.38];
pn = uipanel('Parent', fig, 'Position', [0.74 0.02 0.25 0.96], 'BackgroundColor', fundo, ...
             'BorderType', 'none');
ui = @(estilo, pos, varargin) uicontrol('Parent', pn, 'Style', estilo, 'Units', 'normalized', ...
    'Position', pos, 'BackgroundColor', fundo, 'ForegroundColor', [0.92 0.93 0.95], ...
    'FontSize', 10, varargin{:});
botao = @(pos, texto, cor, fcn) ui('pushbutton', pos, 'String', texto, 'FontWeight', 'bold', ...
    'BackgroundColor', cor, 'Callback', fcn);
lista = {'BackgroundColor', [1 1 1], 'ForegroundColor', [0 0 0]};

ui('text', [0.05 0.950 0.9 0.04], 'String', 'BRAÇO PLOTTER', 'FontSize', 14, 'FontWeight', 'bold');
ui('text', [0.05 0.905 0.9 0.035], 'String', ...
   sprintf('L1 = %.0f cm   L2 = %.0f cm   redução %d:1', 100*S.L1, 100*S.L2, S.reducao));

S.lbl1 = ui('text',   [0.05 0.845 0.9 0.035], 'HorizontalAlignment', 'left');
S.sl1  = ui('slider', [0.05 0.810 0.9 0.035], 'Min', S.q1_lim(1), 'Max', S.q1_lim(2), ...
            'Value', S.q(1), 'Callback', @cb_slider);
S.lbl2 = ui('text',   [0.05 0.760 0.9 0.035], 'HorizontalAlignment', 'left');
S.sl2  = ui('slider', [0.05 0.725 0.9 0.035], 'Min', S.q2_lim(1), 'Max', S.q2_lim(2), ...
            'Value', S.q(2), 'Callback', @cb_slider);

S.chkCan = ui('checkbox', [0.05 0.670 0.9 0.04], 'String', 'Caneta abaixada (riscar)', ...
              'Callback', @cb_caneta);
S.chkMed = ui('checkbox', [0.05 0.625 0.9 0.04], 'String', 'Mostrar medidas', ...
              'Callback', @cb_medidas);

ui('text', [0.05 0.555 0.3 0.035], 'String', 'Forma:', 'HorizontalAlignment', 'left');
S.popForma = ui('popupmenu', [0.35 0.555 0.6 0.04], lista{:}, 'String', ...
    {'Casa', 'Quadrado', 'Círculo', 'Espiral', 'Coração', 'Quadrado + círculo', ...
     'Desenho da tela'});
ui('text', [0.05 0.500 0.3 0.035], 'String', 'Animação:', 'HorizontalAlignment', 'left');
S.popVel = ui('popupmenu', [0.35 0.500 0.6 0.04], lista{:}, 'String', ...
    {'1x (tempo real)', '2x', '5x', '10x', '20x'}, 'Value', 3);

botao([0.05 0.435 0.43 0.05], 'Desenhar',     [0.20 0.55 0.30], @cb_desenhar);
botao([0.52 0.435 0.43 0.05], 'Parar',        [0.65 0.22 0.22], @cb_parar);
botao([0.05 0.375 0.28 0.05], 'Limpar', cinza, @cb_limpar);
botao([0.36 0.375 0.28 0.05], 'Home',   cinza, @cb_home);
botao([0.67 0.375 0.28 0.05], 'Salvar ângulos', cinza, @cb_salvar_juntas);
botao([0.05 0.300 0.28 0.05], '3D',   cinza, @(~,~) view(S.ax, 40, 28));
botao([0.36 0.300 0.28 0.05], 'Topo', cinza, @(~,~) view(S.ax, -90, 90));
botao([0.67 0.300 0.28 0.05], 'Lado', cinza, @(~,~) view(S.ax, 0, 5));
ui('togglebutton', [0.05 0.240 0.9 0.05], 'String', 'Girar câmera com o mouse: DESLIGADO', ...
   'BackgroundColor', cinza, 'Callback', @cb_rotacao);

S.info = ui('text', [0.05 0.04 0.9 0.19], 'HorizontalAlignment', 'left', ...
            'FontName', 'FixedWidth', 'BackgroundColor', [0.11 0.12 0.14]);
ui('text', [0.05 0 0.9 0.035], 'FontSize', 9, 'ForegroundColor', [0.6 0.62 0.66], ...
   'String', 'Arraste na folha para mover a caneta (só risca na A3)');
end

% =====================================================================
%  4. Cinemática
% =====================================================================
function [x, y, xc, yc] = direta(S, q)
% Direta: ângulos das juntas [graus] -> cotovelo (xc, yc) e ponta da caneta (x, y) [m].
% q pode ter várias linhas (uma por instante).
xc = S.L1*cosd(q(:,1));
yc = S.L1*sind(q(:,1));
x  = xc + S.L2*cosd(q(:,1) + q(:,2));
y  = yc + S.L2*sind(q(:,1) + q(:,2));
end

function [q, ok] = inversa(S, x, y)
% Inversa: ponta da caneta (x, y) [m] -> ângulos das juntas [graus].
% O cotovelo continua dobrado para o lado em que está agora (sinal de q2).
% ok = false se o ponto está fora do alcance ou dos limites das juntas.
lado = sign(S.q(2)) + (S.q(2) == 0);
c2 = (x^2 + y^2 - S.L1^2 - S.L2^2) / (2*S.L1*S.L2);       % lei dos cossenos
ok = abs(c2) <= 1;
q2 = lado*acosd(max(min(c2, 1), -1));
q1 = atan2d(y, x) - atan2d(S.L2*sind(q2), S.L1 + S.L2*cosd(q2));
q1 = mod(q1 + 180, 360) - 180;
q = [q1 q2];
ok = ok && q1 >= S.q1_lim(1) && q1 <= S.q1_lim(2) && q2 >= S.q2_lim(1) && q2 <= S.q2_lim(2);
end

function ok = na_folha(S, x, y)
f = S.folha;
ok = x >= f(1) && x <= f(2) && y >= f(3) && y <= f(4);
end

% =====================================================================
%  5. Atualização da tela
% =====================================================================
function S = atualiza(fig, S)
% Recoloca as peças conforme S.q e S.altura, acrescenta a tinta e atualiza os textos.
q = S.q;
[x, y] = direta(S, q);
if S.caneta && ~na_folha(S, x, y)              % a caneta só risca dentro da folha A3
    S.caneta = false; S.altura = 0; set(S.chkCan, 'Value', 0);
    S.aviso = 'Saiu da folha A3: caneta levantada.';
end

% Transformações Homogêneas
% posição de cada corpo (matriz 4x4 do grupo) 
M1 = rotz(q(1));                                               % elo 1 gira no ombro
M2 = M1*transl([S.L1 0 0])*rotz(q(2));                         % elo 2 gira no cotovelo
set(S.g.elo1,   'Matrix', M1);
set(S.g.elo2,   'Matrix', M2);
set(S.g.caneta, 'Matrix', M2*transl([0 0 -S.curso*S.altura]));  % o servo abaixa a caneta
% as polias dos motores giram 3x mais que as juntas (o motor 2 vai sobre o elo 1)
set(S.g.polia_m1, 'Matrix', transl([-0.080 0 0])*rotz(S.reducao*q(1)));
set(S.g.polia_m2, 'Matrix', M1*transl([0.006 0 0])*rotz(S.reducao*q(2)));

% tinta só com a caneta encostada no papel; quando ela sobe, o traço termina
if S.caneta && S.altura >= 0.99
    S = risca(S, x, y);
else
    S = risca(S, NaN, NaN);
end
if get(S.chkMed, 'Value'), atualiza_medidas(S, q); end

% painel
motor = S.reducao*q;                            % ângulo dos motores, na saída da caixa [graus]
pulsos = round(motor/360*S.cpr);                % contagem do encoder de cada motor
estados = {'levantada', 'servo movendo a caneta', 'encostada (riscando)'};
set(S.sl1, 'Value', min(max(q(1), S.q1_lim(1)), S.q1_lim(2)));
set(S.sl2, 'Value', min(max(q(2), S.q2_lim(1)), S.q2_lim(2)));
set(S.lbl1, 'String', sprintf('Ombro  q1 = %6.1f°', q(1)));
set(S.lbl2, 'String', sprintf('Cotovelo  q2 = %6.1f°', q(2)));
set(S.info, 'String', sprintf([' Caneta: x = %5.1f  y = %5.1f cm\n   %s\n' ...
    ' Motor 1: %7.1f°  (%6d pulsos)\n Motor 2: %7.1f°  (%6d pulsos)\n' ...
    ' Encoder: %.2f° por pulso na junta\n Folha A3: x %.1f a %.1f, y %.0f a %.0f cm\n %s'], ...
    100*x, 100*y, estados{1 + (S.altura > 0) + (S.altura >= 0.99)}, ...
    motor(1), pulsos(1), motor(2), pulsos(2), 360/(S.cpr*S.reducao), 100*S.folha, S.aviso));
guidata(fig, S);
end

function S = risca(S, xs, ys)
% Acrescenta tinta nos pontos (xs, ys). NaN = a caneta saiu do papel (o traço termina).
% Para a linha não ficar pesada, guarda um ponto a cada 2 mm.
n_antes = numel(S.tx);
for k = 1:numel(xs)
    comeco = isempty(S.tx) || isnan(S.tx(end));          % ainda não há traço aberto
    if isnan(xs(k))
        if ~comeco                                        % fecha o traço no último ponto
            S.tx(end+1:end+2) = [S.ult(1) NaN];
            S.ty(end+1:end+2) = [S.ult(2) NaN];
        end
    else
        if comeco || hypot(xs(k) - S.tx(end), ys(k) - S.ty(end)) > 2e-3
            S.tx(end+1) = xs(k); S.ty(end+1) = ys(k);
        end
        S.ult = [xs(k) ys(k)];
    end
end
if numel(S.tx) ~= n_antes
    set(S.tinta, 'XData', S.tx, 'YData', S.ty, 'ZData', 0*S.tx + 0.0015);
end
end

function atualiza_medidas(S, q)
% Cotas L1 e L2 de eixo a eixo, com linhas verticais nos eixos do ombro, cotovelo e caneta.
[x, y, xc, yc] = direta(S, q);
z = S.med.z;
set(S.med.L, 'XData', [0 xc x], 'YData', [0 yc y], 'ZData', [z z z]);
set(S.med.eixos, 'XData', [0 0 NaN xc xc NaN x x], 'YData', [0 0 NaN yc yc NaN y y], ...
    'ZData', [0 z NaN 0 z NaN 0 z]);
% textos um pouco para fora do ângulo do cotovelo, para não ficarem atrás das peças
o = -0.04*(sign(q(2)) + (q(2) == 0));
n1 = o*[-sind(q(1)), cosd(q(1))];
n2 = o*[-sind(q(1) + q(2)), cosd(q(1) + q(2))];
set(S.med.t1, 'Position', [xc/2 + n1(1), yc/2 + n1(2), z + 0.02]);
set(S.med.t2, 'Position', [(xc + x)/2 + n2(1), (yc + y)/2 + n2(2), z + 0.02]);
end

% =====================================================================
%  6. Botões e mouse
% =====================================================================
function cb_slider(src, ~)
fig = ancestor(src, 'figure'); S = guidata(fig);
q0 = S.q; q1 = [get(S.sl1, 'Value'), get(S.sl2, 'Value')];
% com a caneta no papel, anda de 1 em 1 grau para a tinta seguir o arco que o braço faz
if S.caneta, n = max(1, ceil(max(abs(q1 - q0)))); else, n = 1; end
for k = 1:n
    S.q = q0 + (q1 - q0)*k/n;
    S = atualiza(fig, S);
end
end

function cb_caneta(src, ~)
% Abaixa ou levanta a caneta. O servo leva S.servo_tempo para andar os 14 mm.
fig = ancestor(src, 'figure'); S = guidata(fig);
if S.desenhando, set(src, 'Value', S.caneta); return; end
S.caneta = logical(get(src, 'Value'));
S.aviso = '';
[x, y] = direta(S, S.q);
if S.caneta && ~na_folha(S, x, y)
    S.caneta = false; set(src, 'Value', 0);
    S.aviso = 'Só dá para abaixar a caneta em cima da folha A3.';
end
a0 = S.altura; a1 = double(S.caneta);
guidata(fig, S);
t0 = tic; s = 0;
while s < 1 && ishandle(fig)
    s = min(1, toc(t0)/S.servo_tempo);
    S = guidata(fig);
    S.altura = a0 + (a1 - a0)*s;
    atualiza(fig, S);
    drawnow limitrate; pause(0.01);
end
end

function cb_medidas(src, ~)
fig = ancestor(src, 'figure'); S = guidata(fig);
if get(src, 'Value'), set(S.med.todas, 'Visible', 'on'); else, set(S.med.todas, 'Visible', 'off'); end
atualiza(fig, S);
end

function cb_rotacao(src, ~)
fig = ancestor(src, 'figure');
if get(src, 'Value')
    rotate3d(fig, 'on');
    set(src, 'String', 'Girar câmera com o mouse: LIGADO');
else
    rotate3d(fig, 'off');
    set(src, 'String', 'Girar câmera com o mouse: DESLIGADO');
    % o rotate3d troca os callbacks do mouse: coloca os nossos de volta
    set(fig, 'WindowButtonDownFcn', @cb_mouse_down, 'WindowButtonMotionFcn', @cb_mouse_move, ...
             'WindowButtonUpFcn', @cb_mouse_up);
end
end

function cb_mouse_down(fig, ~)
S = guidata(fig);
cp = get(fig, 'CurrentPoint'); pos = get(S.ax, 'Position');
if S.desenhando || cp(1) > pos(1) + pos(3), return; end       % clique no painel não conta
S.arrastando = true;
guidata(fig, S);
cb_mouse_move(fig, []);
end

function cb_mouse_move(fig, ~)
S = guidata(fig);
if ~S.arrastando, return; end
% ponto da mesa (z = 0) que está embaixo do mouse
cp = get(S.ax, 'CurrentPoint');
t = -cp(1,3)/(cp(2,3) - cp(1,3));
xy = cp(1,1:2) + t*(cp(2,1:2) - cp(1,1:2));
if ~all(isfinite(xy)), return; end
if S.caneta                                    % caneta abaixada: a ponta não sai da folha A3
    xy = min(max(xy, S.folha([1 3])), S.folha([2 4]));
else                                           % levantada: vai até onde o braço alcança
    r = max(norm(xy), eps);
    xy = xy*min(max(r, abs(S.L1 - S.L2) + 1e-4), S.L1 + S.L2 - 1e-4)/r;
end
set(S.alvo, 'XData', xy(1), 'YData', xy(2), 'ZData', 0.001);
[q, ok] = inversa(S, xy(1), xy(2));
if ok
    S.q = q;
    atualiza(fig, S);
end
drawnow limitrate
end

function cb_mouse_up(fig, ~)
S = guidata(fig);
S.arrastando = false;
set(S.alvo, 'XData', NaN, 'YData', NaN, 'ZData', NaN);
guidata(fig, S);
end

function cb_limpar(src, ~)
fig = ancestor(src, 'figure'); S = guidata(fig);
S.tx = []; S.ty = []; S.ult = [];
set(S.tinta, 'XData', NaN, 'YData', NaN, 'ZData', NaN);
guidata(fig, S);
end

function cb_home(src, ~)
% Volta para a posição inicial com um movimento suave de 1 s, com a caneta levantada.
fig = ancestor(src, 'figure'); S = guidata(fig);
if S.desenhando, return; end
S.caneta = false; S.altura = 0; set(S.chkCan, 'Value', 0);
q0 = S.q; q1 = [-20 80];
t0 = tic; s = 0;
while s < 1 && ishandle(fig)
    s = min(1, toc(t0)/1.0);
    S.q = q0 + (q1 - q0)*(3*s^2 - 2*s^3);
    S = atualiza(fig, S);
    drawnow limitrate; pause(0.01);
end
end

function cb_parar(src, ~)
fig = ancestor(src, 'figure'); S = guidata(fig);
S.parar = true;
guidata(fig, S);
end

% =====================================================================
%  7. Desenho automático (simula o robô real)
% =====================================================================
function cb_desenhar(src, ~)
% Passos: 1) caminho da caneta, 2) ângulos pedidos às juntas, 3) motores seguindo
% esses ângulos, 4) reprodução na tela com a tinta por onde a caneta passou de verdade.
fig = ancestor(src, 'figure'); S = guidata(fig);
if S.desenhando, return; end
nomes = get(S.popForma, 'String'); forma = get(S.popForma, 'Value');
if forma == numel(nomes)                                       % desenho do software de desenho
    [tracos, msg] = ler_desenho_csv(S);
    if isempty(tracos)
        S.aviso = msg; atualiza(fig, S); return
    end
else
    tracos = forma_tracos(forma, [mean(S.folha(1:2)) 0], 0.15);   % no meio da folha A3
end

[x0, y0] = direta(S, S.q);
[p, can] = trajetoria(S, tracos, [x0 y0]);                     % 1)
qd = zeros(size(p)); ok = true(size(p, 1), 1);
for k = 1:size(p, 1)
    [qd(k,:), ok(k)] = inversa(S, p(k,1), p(k,2));             % 2)
end
if ~all(ok)
    S.aviso = 'Essa forma sai do alcance do braço.';
    atualiza(fig, S);
    return
end
q = simula_motores(S, qd);                                     % 3)
[xr, yr] = direta(S, q);                                       % onde a caneta passa de verdade
no_papel = can >= 0.99;
erro = max([0; hypot(xr(no_papel) - p(no_papel,1), yr(no_papel) - p(no_papel,2))]);
xr(~no_papel) = NaN;                                           % fora do papel não deixa tinta
S.ultimo = struct('nome', nomes{forma}, 'p', p, 'qd', qd, 'can', can);   % para "Salvar ângulos"

S.desenhando = true; S.parar = false; S.aviso = '';            % 4)
guidata(fig, S);
fatores = [1 2 5 10 20];
fator = fatores(get(S.popVel, 'Value'));
N = size(q, 1); i = 1; t0 = tic;
while i < N && ishandle(fig)
    S = guidata(fig);
    if S.parar, break; end
    i_novo = min(N, 1 + floor(toc(t0)*fator/S.dt));            % instante da simulação agora
    S = risca(S, xr(i+1:i_novo), yr(i+1:i_novo));              % tinta de todos os pontos novos
    i = i_novo;
    S.q = q(i,:); S.altura = can(i); S.caneta = can(i) > 0;
    set(S.chkCan, 'Value', double(S.caneta));
    atualiza(fig, S);
    drawnow limitrate; pause(0.01);
end
if ~ishandle(fig), return; end
S = guidata(fig);
if S.parar
    S.aviso = 'Desenho interrompido.';
else
    S.aviso = sprintf('%s: %.1f s no robô real\n erro máx. da caneta: %.2f mm', ...
                      nomes{forma}, (N - 1)*S.dt, 1000*erro);
end
S.desenhando = false; S.parar = false; S.caneta = false; S.altura = 0;
set(S.chkCan, 'Value', 0);
atualiza(fig, S);
end

function tracos = forma_tracos(forma, c, L)
% Traços da forma número "forma" (ordem do menu), com centro c e tamanho L [m].
% Cada traço é uma lista de pontos [x y]; a caneta levanta entre um traço e outro.
h = L/2;
switch forma
    case 1   % casa vista de cima: o telhado aponta para longe da base (+x)
        uv = {[-h -h; h -h; h 0.3*h; -h 0.3*h; -h -h], ...                          % paredes
              [-1.15*h 0.3*h; 0 1.05*h; 1.15*h 0.3*h], ...                           % telhado
              [-0.25*h -h; -0.25*h -0.35*h; 0.15*h -0.35*h; 0.15*h -h], ...          % porta
              [0.4*h -0.3*h; 0.8*h -0.3*h; 0.8*h 0.05*h; 0.4*h 0.05*h; 0.4*h -0.3*h]};  % janela
        tracos = cellfun(@(p) [c(1) + p(:,2), c(2) - p(:,1)], uv, 'UniformOutput', false);
    case 2   % quadrado
        tracos = {c + [-h -h; h -h; h h; -h h; -h -h]};
    case 3   % círculo
        a = linspace(0, 2*pi, 181)';
        tracos = {c + h*[cos(a) sin(a)]};
    case 4   % espiral
        a = linspace(0, 6*pi, 500)';
        tracos = {c + (h*a/(6*pi)).*[cos(a) sin(a)]};
    case 5   % coração, com o topo para longe da base (+x)
        t = linspace(0, 2*pi, 200)';
        tracos = {c + (L/34)*[13*cos(t) - 5*cos(2*t) - 2*cos(3*t) - cos(4*t), 16*sin(t).^3]};
    case 6   % quadrado + círculo
        tracos = [forma_tracos(2, c, L), forma_tracos(3, c, 0.7*L)];
end
end

function [tracos, msg] = ler_desenho_csv(S, arquivo) % FUNÇÃO QUE BUSCAR O LER_DESENHO CSV
% Lê o coordenadas.csv do software de desenho e devolve os traços em metros,
% no sistema do robô (colunas x_robo_mm e y_robo_mm, medidas do eixo do ombro).
% Formato: traco,x_mm,y_mm,caneta,x_robo_mm,y_robo_mm (uma linha por ponto).
tracos = {}; msg = '';
if nargin < 2
    % o software de desenho grava sempre em ../desenho/coordenadas.csv; se não achar, pergunta
    pasta = fullfile(fileparts(mfilename('fullpath')), '..', 'desenho');
    arquivo = fullfile(pasta, 'coordenadas.csv');
    if ~exist(arquivo, 'file')
        if ~exist(pasta, 'dir'), pasta = pwd; end
        [nome, dir_] = uigetfile({'*.csv', 'Coordenadas (*.csv)'}, ...
                                 'Arquivo do software de desenho', pasta);
        if isequal(nome, 0), msg = 'Nenhum desenho: abra o software de desenho e desenhe.'; return; end
        arquivo = fullfile(dir_, nome);
    end
end
fid = fopen(arquivo, 'r');
if fid < 0, msg = 'Não consegui abrir o arquivo.'; return; end
cab = fgetl(fid);
C = textscan(fid, '%f%f%f%f%f%f', 'Delimiter', ',', 'CollectOutput', true);
fclose(fid);
M = C{1};
if ~ischar(cab) || isempty(strfind(cab, 'x_robo_mm')) || isempty(M) || any(isnan(M(:)))
    msg = 'CSV inválido: use a aba CSV do software de desenho.'; return
end
ids = unique(M(:,1), 'stable');
for k = 1:numel(ids)
    tracos{end+1} = M(M(:,1) == ids(k), 5:6)/1000; %#ok<AGROW>   % mm -> m
end
P = M(:,5:6)/1000; f = S.folha; tol = 1e-6;
fora = P(:,1) < f(1) - tol | P(:,1) > f(2) + tol | P(:,2) < f(3) - tol | P(:,2) > f(4) + tol;
if any(fora)
    tracos = {}; msg = sprintf('%d pontos do CSV estão fora da folha A3.', sum(fora));
end
end

function cb_salvar_juntas(src, ~)
% Grava o juntas.csv do último desenho: é a referência que vai para os motores.
% Uma linha a cada S.dt: tempo, ponta da caneta, ângulos das juntas, caneta e pulsos.
fig = ancestor(src, 'figure'); S = guidata(fig);
if isempty(S.ultimo)
    S.aviso = 'Faça um desenho antes de salvar.'; atualiza(fig, S); return
end
[nome, dir_] = uiputfile('juntas.csv', 'Salvar ângulos das juntas');
if isequal(nome, 0), return; end
salvar_juntas(S, S.ultimo, fullfile(dir_, nome));
S.aviso = ['Ângulos salvos em ' nome];
atualiza(fig, S);
end

function salvar_juntas(S, U, arquivo)
n = size(U.qd, 1);
t = (0:n-1)'*S.dt;
pulsos = round(S.reducao*U.qd/360*S.cpr);       % contagem esperada do encoder de cada motor
fid = fopen(arquivo, 'w');
fprintf(fid, '# %s | dt = %g s | L1 = %g m, L2 = %g m | redução %d:1 | %d pulsos/volta no motor\n', ...
        U.nome, S.dt, S.L1, S.L2, S.reducao, S.cpr);
fprintf(fid, 't_s,x_mm,y_mm,q1_graus,q2_graus,caneta,pulsos_m1,pulsos_m2\n');
fprintf(fid, '%.3f,%.2f,%.2f,%.3f,%.3f,%.2f,%d,%d\n', ...
        [t, 1000*U.p, U.qd, U.can, pulsos]');
fclose(fid);
end

function [p, can] = trajetoria(S, tracos, inicio)
% Caminho da caneta amostrado a cada S.dt. Para cada traço: viagem com a caneta
% levantada, servo desce, traço desenhado, servo sobe.
% p = pontos [x y];  can = 0 (levantada) ... 1 (no papel).
n_servo = round(S.servo_tempo/S.dt);
rampa = (1:n_servo)'/n_servo;
p = inicio; can = 0;
for k = 1:numel(tracos)
    tr = tracos{k};
    viagem = perfil([p(end,:); tr(1,:)], S.v_viagem, S.acel, S.dt);
    traco  = perfil(tr, S.v_desenho, S.acel, S.dt);
    p = [p; viagem; repmat(tr(1,:), n_servo, 1); traco; repmat(tr(end,:), n_servo, 1)]; %#ok<AGROW>
    can = [can; zeros(size(viagem, 1), 1); rampa; ones(size(traco, 1), 1); 1 - rampa];   %#ok<AGROW>
end
end

function pts = perfil(poli, v, a, dt)
% Pontos da polilinha "poli" a cada dt, com velocidade até v e aceleração até a,
% parando no começo, no fim e em cada canto vivo (mais de 30 graus).
d = sqrt(sum(diff(poli).^2, 2));
poli = poli([true; d > 1e-9], :);                     % tira pontos repetidos
if size(poli, 1) < 2, pts = zeros(0, 2); return; end
seg = diff(poli);
L = sqrt(sum(seg.^2, 2));
sv = [0; cumsum(L)];                                  % distância percorrida até cada vértice
u = seg./L;                                           % direção de cada segmento
paradas = sv([true; sum(u(1:end-1,:).*u(2:end,:), 2) < cosd(30); true]);
% velocidade em cada ponto do caminho: v = sqrt(2*a*d), d = distância até a parada mais próxima
s = linspace(0, sv(end), ceil(sv(end)/(v*dt/4)) + 2)';
vel = min(v, sqrt(2*a*min(abs(s - paradas'), [], 2)));
vel = max(vel, 1e-3*v);
t = [0; cumsum(2*diff(s)./(vel(1:end-1) + vel(2:end)))];   % tempo para chegar em cada ponto
tq = [(dt:dt:t(end))'; t(end)];                       % instantes de amostragem
sq = interp1(t, s, tq);
pts = [interp1(sv, poli(:,1), sq), interp1(sv, poli(:,2), sq)];
end

function q = simula_motores(S, qd)
% Os dois motores seguindo os ângulos pedidos qd (Nx2, graus). Cada motor é um
% sistema de 1ª ordem com limite de velocidade, controle P + feedforward e posição
% lida pelo encoder (em pulsos). Devolve os ângulos reais das juntas [graus].
ref = deg2rad(qd)*S.reducao;                  % ângulo pedido a cada motor [rad]
vel_ref = [gradient(ref(:,1), S.dt), gradient(ref(:,2), S.dt)];
vel_max = S.motor_rpm*2*pi/60;
pulso = 2*pi/S.cpr;                           % um pulso do encoder [rad]
N = size(ref, 1);
ang = zeros(N, 2); vel = zeros(N, 2);         % ângulo e velocidade reais dos motores
ang(1,:) = ref(1,:);
for k = 1:N-1
    medido = round(ang(k,:)/pulso)*pulso;                     % o que o encoder enxerga
    comando = vel_ref(k,:) + S.Kp*(ref(k,:) - medido);        % feedforward + proporcional
    comando = max(min(comando, vel_max), -vel_max);
    vel(k+1,:) = vel(k,:) + S.dt/S.motor_tau*(comando - vel(k,:));
    ang(k+1,:) = ang(k,:) + S.dt*vel(k+1,:);
end
q = rad2deg(ang/S.reducao);
end

% =====================================================================
%  8. Auxiliares
% =====================================================================
function M = rotz(graus)
% matriz 4x4 de rotação em torno do eixo z
M = [cosd(graus) -sind(graus) 0 0; sind(graus) cosd(graus) 0 0; 0 0 1 0; 0 0 0 1];
end

function M = transl(v)
% matriz 4x4 de translação
M = eye(4); M(1:3,4) = v(:);
end

function caixa(pai, xs, ys, zs, cor)
% caixa retangular entre xs(1)..xs(2), ys(1)..ys(2), zs(1)..zs(2)
[X, Y, Z] = ndgrid(xs, ys, zs);
patch('Parent', pai, 'Vertices', [X(:) Y(:) Z(:)], 'FaceColor', cor, 'EdgeColor', 'none', ...
      'Faces', [1 2 4 3; 5 6 8 7; 1 2 6 5; 3 4 8 7; 1 3 7 5; 2 4 8 6]);
end

function [F, V] = ler_stl(arquivo)
% Lê um arquivo STL binário: F = triângulos (índices dos vértices), V = vértices [m].
fid = fopen(arquivo, 'r');
fread(fid, 80, 'uint8');                                 % cabeçalho
n = fread(fid, 1, 'uint32');                             % número de triângulos
dados = fread(fid, [12, n], '12*float32=>double', 2);    % normal + 3 vértices (pula 2 bytes)
fclose(fid);
[V, ~, idx] = unique(reshape(dados(4:12,:), 3, [])', 'rows');   % junta vértices repetidos
F = reshape(idx, 3, [])';
end
