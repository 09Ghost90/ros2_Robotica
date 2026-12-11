function [q, ok] = cinematica_inversa(p, P, cotovelo)
% CINEMATICA_INVERSA  Ângulos das juntas para levar a caneta ao ponto p.
%   p : Nx2 [x y] [m]
%   cotovelo : +1 ou -1 (opcional, padrão P.cotovelo)
%   q  : Nx2 [q1 q2] em rad
%   ok : Nx1 lógico, falso se o ponto está fora do alcance ou dos limites

if nargin < 3, cotovelo = P.cotovelo; end

x = p(:,1);
y = p(:,2);
r2 = x.^2 + y.^2;

c2 = (r2 - P.L1^2 - P.L2^2) / (2*P.L1*P.L2);
alcancavel = abs(c2) <= 1;
c2 = max(min(c2, 1), -1);
s2 = cotovelo * sqrt(1 - c2.^2);

q2 = atan2(s2, c2);
q1 = atan2(y, x) - atan2(P.L2*s2, P.L1 + P.L2*c2);
q1 = atan2(sin(q1), cos(q1));          % normaliza para [-pi, pi]

q = [q1, q2];
ok = alcancavel ...
   & q1 >= P.q1_lim(1) & q1 <= P.q1_lim(2) ...
   & q2 >= P.q2_lim(1) & q2 <= P.q2_lim(2);
end
