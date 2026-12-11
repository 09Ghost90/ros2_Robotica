function desenha_folha(P, ax)
% DESENHA_FOLHA  Contorno da folha A3 na posição real, vista de cima.
if nargin < 2, ax = gca; end
x = P.dist_x + [0 1 1 0 0]*P.folha_x;
y = P.dist_y - [0 0 1 1 0]*P.folha_y;
plot(ax, x, y, '-', 'Color', [0.45 0.45 0.45], 'LineWidth', 1.2);
end
