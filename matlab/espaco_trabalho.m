function espaco_trabalho(P, ax)
% ESPACO_TRABALHO  Desenha a área alcançável pela caneta (vista de cima).
%   Considera os limites das juntas definidos em parametros_plotter.

if nargin < 1 || isempty(P), P = parametros_plotter(); end
if nargin < 2, figure('Name', 'Espaço de trabalho'); ax = gca; end

[Q1, Q2] = meshgrid(linspace(P.q1_lim(1), P.q1_lim(2), 120), ...
                    linspace(P.q2_lim(1), P.q2_lim(2), 120));
pts = cinematica_direta([Q1(:) Q2(:)], P);

hold(ax, 'on');
plot(ax, pts(:,1), pts(:,2), '.', 'Color', [0.75 0.85 1], 'MarkerSize', 4);

% Círculos de alcance máximo e mínimo (sem limites de junta)
a = linspace(0, 2*pi, 200);
plot(ax, (P.L1+P.L2)*cos(a), (P.L1+P.L2)*sin(a), 'b--');
plot(ax, abs(P.L1-P.L2)*cos(a), abs(P.L1-P.L2)*sin(a), 'b--');

desenha_base_2d(ax, P);
desenha_folha(P, ax);
axis(ax, 'equal'); grid(ax, 'on');
xlabel(ax, 'x [m]'); ylabel(ax, 'y [m]');
title(ax, sprintf('Espaço de trabalho  (L1 = %.1f cm, L2 = %.2f cm)', ...
      100*P.L1, 100*P.L2));
end

function desenha_base_2d(ax, P)
b = P.base_lado;
f = P.base_frente;
x = [f-b, f, f, f-b, f-b];
y = [-b/2, -b/2, b/2, b/2, -b/2];
fill(ax, x, y, [0.6 0.6 0.6], 'FaceAlpha', 0.5, 'EdgeColor', 'k');
plot(ax, 0, 0, 'k+', 'MarkerSize', 10, 'LineWidth', 2);
end
