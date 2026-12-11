%% COMPARAR_LOG_REAL  Desenho feito pelo robô de verdade, a partir do log do ESP32.
%  Compara a posição pedida com a medida nos sensores AS5048A.
%  Para usar outro desenho, troque o arquivo (os logs_*.csv salvos pelo enviar_csv.py).
clear; close all; clc;

P = parametros_plotter();
arquivo = fullfile(fileparts(mfilename('fullpath')), 'dados', 'log_real_casa.csv');
L = readtable(arquivo);

t     = L.timestamp - L.timestamp(1);
q_med = [L.reading_angle0, L.reading_angle1];       % medido [rad]
q_ref = [L.cmd_angle0, L.cmd_angle1];               % pedido [rad]
p_med = cinematica_direta(q_med, P);
p_ref = cinematica_direta(q_ref, P);
erro  = 1000*sqrt(sum((p_med - p_ref).^2, 2));      % [mm]
e_q   = rad2deg(q_ref - q_med);

fprintf('%s: %d amostras, %.1f s\n', 'Log real', numel(t), t(end));
fprintf('Erro da caneta:   médio %.2f mm, máximo %.2f mm\n', mean(erro), max(erro));
fprintf('Erro das juntas (rms): ombro %.2f graus, cotovelo %.2f graus\n', sqrt(mean(e_q.^2)));

figure('Name', 'Robô real', 'Color', 'w', 'Position', [100 100 1100 750]);
subplot(2,2,1); hold on;
desenha_folha(P);
plot(p_ref(:,1), p_ref(:,2), 'k-', p_med(:,1), p_med(:,2), 'r-');
axis equal; grid on; xlabel('x [m]'); ylabel('y [m]');
title('Caneta: pedido (preto) x medido (vermelho)');
subplot(2,2,2);
plot(t, rad2deg(q_ref), '--', t, rad2deg(q_med), '-'); grid on;
xlabel('t [s]'); ylabel('ângulo [graus]'); title('Juntas');
legend('q1 pedido', 'q2 pedido', 'q1 medido', 'q2 medido', 'Location', 'best');
subplot(2,2,3);
plot(t, erro, 'b-'); grid on; xlabel('t [s]'); ylabel('erro [mm]'); title('Erro de posição da caneta');
subplot(2,2,4);
plot(t, L.pid_output_arm0, t, L.pid_output_arm1); grid on;
xlabel('t [s]'); ylabel('duty [%]'); title('Potência nos motores'); legend('ombro', 'cotovelo');
