function tracos = ler_desenho_csv(arquivo, P)
% LER_DESENHO_CSV  Lê um desenho pen,x,y (o mesmo CSV que vai para o ESP32).
%   No CSV, em cm na folha: x = 0 na borda perto do robô, y = 0 na borda esquerda.
%   Devolve os traços {Nx2, ...} em metros, a partir do eixo do ombro.
M = readmatrix(arquivo, 'NumHeaderLines', 1);
p = folha_para_robo(M(:,2:3), P);
abaixada = M(:,1) > 0;

tracos = {};
atual = p(1,:);
for k = 2:size(p, 1)
    if abaixada(k)
        atual(end+1,:) = p(k,:);                     %#ok<AGROW>
    else
        if size(atual, 1) > 1, tracos{end+1} = atual; end   %#ok<AGROW>
        atual = p(k,:);
    end
end
if size(atual, 1) > 1, tracos{end+1} = atual; end
end
