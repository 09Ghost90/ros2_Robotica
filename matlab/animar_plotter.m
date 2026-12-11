function animar_plotter(T, q, P, opcoes)
% ANIMAR_PLOTTER  Animação 3D do braço desenhando.
%   T : trajetória (para o estado da caneta)
%   q : Nx2 ângulos das juntas a animar [rad]
%   opcoes.passo   : desenha 1 a cada 'passo' amostras (padrão 8)
%   opcoes.video   : nome do arquivo .mp4/.avi para gravar ('' = não grava)
%   opcoes.desejado: Nx2 trajetória desejada para mostrar em cinza (opcional)

if nargin < 4, opcoes = struct(); end
if ~isfield(opcoes, 'passo'), opcoes.passo = 8; end
if ~isfield(opcoes, 'video'), opcoes.video = ''; end

z_braco = 0.04;                                   % altura dos elos sobre o papel (visual)
[p, cot] = cinematica_direta(q, P);

fig = figure('Name', 'Simulação do braço plotter', 'Color', 'w');
ax = axes('Parent', fig); hold(ax, 'on');
axis(ax, 'equal'); grid(ax, 'on'); view(ax, 35, 30);
R = P.L1 + P.L2 + 0.02;
xlim(ax, [-P.base_lado, R]); ylim(ax, [-R, R]); zlim(ax, [0, P.base_altura + 0.03]);
xlabel(ax, 'x [m]'); ylabel(ax, 'y [m]'); zlabel(ax, 'z [m]');

desenha_base_3d(ax, P);
if isfield(opcoes, 'desejado') && ~isempty(opcoes.desejado)
    d = opcoes.desejado; d(T.caneta < 0.99, :) = NaN;
    plot3(ax, d(:,1), d(:,2), zeros(size(d,1),1), '-', 'Color', [0.8 0.8 0.8]);
end

h_tinta = plot3(ax, NaN, NaN, NaN, 'b-', 'LineWidth', 1.5);
h_elo1  = plot3(ax, [0 0], [0 0], [z_braco z_braco], '-', 'Color', [0.2 0.2 0.2], 'LineWidth', 8);
h_elo2  = plot3(ax, [0 0], [0 0], [z_braco z_braco], '-', 'Color', [0.4 0.4 0.4], 'LineWidth', 6);
h_junt  = plot3(ax, [0 0], [0 0], [z_braco z_braco], 'o', 'MarkerSize', 10, ...
                'MarkerFaceColor', [0.9 0.9 0.9], 'MarkerEdgeColor', 'k');
h_can   = plot3(ax, [0 0], [0 0], [0 z_braco], 'r-', 'LineWidth', 2);
h_txt   = title(ax, '');

tinta = nan(size(p,1), 2);
gravar = ~isempty(opcoes.video);
if gravar
    vw = VideoWriter(opcoes.video); vw.FrameRate = 30; open(vw);
end

for k = 1:opcoes.passo:size(p,1)
    idx = max(1, k-opcoes.passo+1):k;
    abaixada = T.caneta(idx) >= 0.99;
    tinta(idx(abaixada), :) = p(idx(abaixada), :);
    tinta(idx(~abaixada), :) = NaN;

    z_ponta = (1 - T.caneta(k)) * P.caneta_curso;
    set(h_tinta, 'XData', tinta(1:k,1), 'YData', tinta(1:k,2), 'ZData', zeros(k,1));
    set(h_elo1, 'XData', [0 cot(k,1)], 'YData', [0 cot(k,2)]);
    set(h_elo2, 'XData', [cot(k,1) p(k,1)], 'YData', [cot(k,2) p(k,2)]);
    set(h_junt, 'XData', [0 cot(k,1)], 'YData', [0 cot(k,2)]);
    set(h_can,  'XData', [p(k,1) p(k,1)], 'YData', [p(k,2) p(k,2)], 'ZData', [z_ponta z_braco]);
    if T.caneta(k) >= 0.99, est = 'abaixada'; else, est = 'levantada'; end
    set(h_txt, 'String', sprintf('t = %5.2f s   q1 = %6.1f°   q2 = %6.1f°   caneta %s', ...
        T.t(k), rad2deg(q(k,1)), rad2deg(q(k,2)), est));
    drawnow;
    if gravar, writeVideo(vw, getframe(fig)); end
end
if gravar, close(vw); end
end

function desenha_base_3d(ax, P)
b = P.base_lado; h = P.base_altura;
x1 = P.base_frente; x0 = x1 - b; y0 = -b/2; y1 = b/2;
V = [x0 y0 0; x1 y0 0; x1 y1 0; x0 y1 0; x0 y0 h; x1 y0 h; x1 y1 h; x0 y1 h];
F = [1 2 3 4; 5 6 7 8; 1 2 6 5; 2 3 7 6; 3 4 8 7; 4 1 5 8];
patch(ax, 'Vertices', V, 'Faces', F, 'FaceColor', [0.6 0.6 0.6], ...
      'FaceAlpha', 0.35, 'EdgeColor', 'k');
% eixo do ombro
plot3(ax, [0 0], [0 0], [0 h + 0.02], 'k-', 'LineWidth', 2);
% folha A3 na posição real
desenha_folha(P, ax);
end
