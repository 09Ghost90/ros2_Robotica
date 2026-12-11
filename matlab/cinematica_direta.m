function [p, cotovelo] = cinematica_direta(q, P)
% CINEMATICA_DIRETA  Posição da caneta a partir dos ângulos das juntas.
%   q : Nx2 [q1 q2] em rad (q2 relativo ao elo 1)
%   p : Nx2 [x y] da ponta da caneta [m]
%   cotovelo : Nx2 [x y] do eixo do cotovelo [m]

q1 = q(:,1);
q2 = q(:,2);
cotovelo = [P.L1*cos(q1), P.L1*sin(q1)];
p = cotovelo + [P.L2*cos(q1+q2), P.L2*sin(q1+q2)];
end
