function p = folha_para_robo(f, P)
% FOLHA_PARA_ROBO  Folha [x y] em cm -> eixo do ombro [x y] em m.
%   Igual ao paper_to_robot do firmware: X = x + DIST_X, Y = DIST_Y - y
p = [f(:,1)/100 + P.dist_x, P.dist_y - f(:,2)/100];
end
