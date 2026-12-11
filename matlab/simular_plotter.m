%% SIMULAR_PLOTTER  Simulação do braço robótico plotter (SCARA 2 elos + caneta)
%  Rode este script no MATLAB (botão Run ou F5) com a pasta dos arquivos
%  como pasta atual. Não precisa de nenhum toolbox.
%
%  Etapas:
%   1) parâmetros do braço       (parametros_plotter.m)
%   2) trajetória da caneta      (gerar_trajetoria.m)
%   3) cinemática inversa        (cinematica_inversa.m)
%   4) ângulos e velocidades dos motores (com a redução 20T -> 60T)
%   5) simulação dos motores com controle e encoder (simular_controle.m)
%   6) animação 3D desenhando    (animar_plotter.m)
%   7) gráficos de análise

clear; close all; clc;

%% 1) Parâmetros
P = parametros_plotter();

%% 2) Trajetória: troque a forma aqui
%  'quadrado' | 'circulo' | 'casa' | 'espiral' | 'demo'
%  ou passe seus próprios traços, ex.: {[0.25 -0.05; 0.35 0.05], [0.25 0.05; 0.35 -0.05]}
%  ou um CSV do projeto (pen,x,y), como aqui:
pasta   = fileparts(mfilename('fullpath'));
forma   = ler_desenho_csv(fullfile(pasta, 'dados', 'casa_fw.csv'), P);
centro  = P.centro;         % centro do desenho [m] (só para as formas prontas)
tamanho = 0.10;            % [m]
T = gerar_trajetoria(forma, P, centro, tamanho);
fprintf('Trajetória: %d amostras, %.1f s\n', numel(T.t), T.t(end));

%% 3) Cinemática inversa
[qd, ok] = cinematica_inversa(T.p, P);
if ~all(ok)
    ruins = find(~ok);
    error(['%d pontos fora do alcance ou dos limites das juntas ' ...
           '(primeiro em x = %.3f, y = %.3f). Mude centro/tamanho.'], ...
           numel(ruins), T.p(ruins(1),1), T.p(ruins(1),2));
end
qd = unwrap(qd);

% Confere: a cinemática direta deve devolver a trajetória
erro_ik = max(sqrt(sum((cinematica_direta(qd, P) - T.p).^2, 2)));
fprintf('Erro da cinemática inversa -> direta: %.2e m\n', erro_ik);

%% 4) Motores
qmd  = juntas_para_motores(qd, P);
wmd  = [gradient(qmd(:,1), P.dt), gradient(qmd(:,2), P.dt)];
rpm_pico = max(abs(wmd)) * 60/(2*pi);
fprintf('Rotação de pico pedida aos motores: M1 = %.1f rpm, M2 = %.1f rpm (limite %.0f rpm)\n', ...
        rpm_pico(1), rpm_pico(2), P.motor_rpm_max);
if any(rpm_pico > P.motor_rpm_max)
    warning('A trajetória pede mais rotação que o motor aguenta. Reduza P.v_desenho/P.v_viagem.');
end

%% 5) Simulação com controle e encoder
S = simular_controle(T, qd, P);
desenhando = T.caneta >= 0.99;
fprintf('Resolução do sensor na junta: %.3f° (J1), %.3f° (J2)\n', rad2deg(S.resolucao_junta));
fprintf('Erro da caneta enquanto desenha: médio %.2f mm, máximo %.2f mm\n', ...
        1000*mean(S.erro(desenhando)), 1000*max(S.erro(desenhando)));

%% 6) Animação
animar = true;                % false: vai direto para os gráficos
opcoes.passo    = 40;         % aumente para animar mais rápido
opcoes.video    = '';         % ex.: 'plotter.mp4' para gravar
opcoes.desejado = T.p;
if animar, animar_plotter(T, S.q, P, opcoes); end

%% 7) Gráficos
figure('Name', 'Análise', 'Color', 'w');

subplot(2,2,1);
espaco_trabalho(P, gca);
d = T.p;   d(~desenhando,:) = NaN;
r = S.p;   r(~desenhando,:) = NaN;
plot(d(:,1), d(:,2), 'k-', r(:,1), r(:,2), 'r-');
title('Desenho: desejado (preto) x real (vermelho)');

subplot(2,2,2);
plot(T.t, rad2deg(qd), '--', T.t, rad2deg(S.q), '-');
grid on; xlabel('t [s]'); ylabel('ângulo [°]');
legend('q1 desejado', 'q2 desejado', 'q1 real', 'q2 real', 'Location', 'best');
title('Ângulos das juntas');

subplot(2,2,3);
plot(T.t, S.wm*60/(2*pi)); hold on;
plot(T.t([1 end]), P.motor_rpm_max*[1 1], 'k:', T.t([1 end]), -P.motor_rpm_max*[1 1], 'k:');
grid on; xlabel('t [s]'); ylabel('rpm');
legend('motor 1', 'motor 2', 'limite', 'Location', 'best');
title('Rotação dos motores (saída da caixa)');

subplot(2,2,4);
e = 1000*S.erro; e(~desenhando) = NaN;
plot(T.t, e, 'b-', T.t, T.caneta, 'g-');
grid on; xlabel('t [s]'); ylabel('erro [mm]');
legend('erro da caneta (desenhando)', 'caneta (1 = abaixada)', 'Location', 'best');
title('Erro de posição da caneta');
