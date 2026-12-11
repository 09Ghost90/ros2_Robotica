%% PLOTTER_SIMULINK  Simulação do braço plotter no Simulink
%  1) monta o modelo plotter_simulink.slx (criar_modelo_plotter.m)
%  2) gera a trajetória do desenho e coloca no workspace
%  3) roda o modelo no Simulink
%  4) mostra os resultados e anima o braço
%
%  Precisa do MATLAB + Simulink (sem Simscape). Deixe todos os arquivos .m
%  da pasta juntos e rode este script (Run / F5).
%  Depois da primeira vez, você pode abrir o plotter_simulink.slx e apertar
%  Run direto no Simulink (as variáveis continuam no workspace).

clear; close all; clc;

%% 1) Parâmetros e trajetória
P = parametros_plotter();

%  'quadrado' | 'circulo' | 'casa' | 'espiral' | 'demo', ou um CSV do projeto (pen,x,y):
pasta  = fileparts(mfilename('fullpath'));
forma  = ler_desenho_csv(fullfile(pasta, 'dados', 'casa_fw.csv'), P);
centro = P.centro;           % centro do desenho [m] (só para as formas prontas)
T = gerar_trajetoria(forma, P, centro, 0.10);

% variáveis que o modelo lê do workspace
traj_xy     = [T.t, T.p];             % [t x y]
traj_caneta = [T.t, T.caneta];        % [t caneta]
Tfinal      = T.t(end);
qm0         = juntas_para_motores(cinematica_inversa(T.p(1,:), P), P)';   % posição inicial dos motores

%% 2) Monta o modelo (sempre recria, para pegar mudanças nos parâmetros)
mdl = criar_modelo_plotter(P, 'plotter_simulink');

%% 3) Roda no Simulink
fprintf('Rodando o Simulink (%.1f s de simulação)...\n', Tfinal);
out = sim(mdl);

t      = out.tout;
p_real = como_matriz(out.get('p_real'));
q_real = como_matriz(out.get('q_real'));
q_ref  = como_matriz(out.get('q_ref'));
w_mot  = como_matriz(out.get('w_motor'));
can    = interp1(T.t, T.caneta, t, 'linear', 0);
p_ref  = interp1(T.t, T.p, t);

desenhando = can >= 0.99;
erro = sqrt(sum((p_real - p_ref).^2, 2));
fprintf('Erro da caneta enquanto desenha: médio %.2f mm, máximo %.2f mm\n', ...
        1000*mean(erro(desenhando)), 1000*max(erro(desenhando)));

%% 4) Gráficos
figure('Name', 'Resultados do Simulink', 'Color', 'w');
subplot(2,2,1);
espaco_trabalho(P, gca);
d = p_ref;  d(~desenhando,:) = NaN;
r = p_real; r(~desenhando,:) = NaN;
plot(d(:,1), d(:,2), 'k-', r(:,1), r(:,2), 'r-');
title('Desenho: desejado (preto) x Simulink (vermelho)');

subplot(2,2,2);
plot(t, rad2deg(q_ref), '--', t, rad2deg(q_real), '-'); grid on;
xlabel('t [s]'); ylabel('ângulo [°]'); title('Juntas');
legend('q1 ref', 'q2 ref', 'q1 real', 'q2 real', 'Location', 'best');

subplot(2,2,3);
plot(t, w_mot*60/(2*pi)); grid on;
xlabel('t [s]'); ylabel('rpm'); title('Rotação dos motores');
legend('motor 1', 'motor 2', 'Location', 'best');

subplot(2,2,4);
e = 1000*erro; e(~desenhando) = NaN;
plot(t, e); grid on;
xlabel('t [s]'); ylabel('erro [mm]'); title('Erro da caneta (desenhando)');

%% 5) Animação 3D com o resultado do Simulink
Tanim.t = t; Tanim.caneta = can;
opcoes.passo = max(1, round(0.2/(t(2) - t(1))));
opcoes.desejado = p_ref;
animar_plotter(Tanim, q_real, P, opcoes);

% -------------------------------------------------------------------------
function M = como_matriz(v)
% To Workspace pode salvar sinais 2x1 como 2x1xN; converte para Nx2
v = squeeze(v);
if size(v,1) == 2 && size(v,2) ~= 2
    v = v.';
end
M = v;
end
