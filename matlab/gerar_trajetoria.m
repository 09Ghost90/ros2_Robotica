function T = gerar_trajetoria(forma, P, centro, tamanho)
% GERAR_TRAJETORIA  Trajetória da caneta (x, y, caneta) amostrada em P.dt.
%   forma   : 'quadrado' | 'circulo' | 'casa' | 'espiral' | 'demo'
%             ou um cell array de traços {Nx2, Mx2, ...} em metros
%   centro  : [x y] do centro do desenho [m]   (padrão P.centro)
%   tamanho : tamanho característico [m]       (padrão 0.10)
%
%   T.t      : Nx1 tempo [s]
%   T.p      : Nx2 posição desejada da caneta [m]
%   T.caneta : Nx1 estado da caneta, 0 = levantada, 1 = encostada no papel
%   T.tracos : traços usados (para referência)

if nargin < 1 || isempty(forma),   forma   = 'demo'; end
if nargin < 2 || isempty(P),       P       = parametros_plotter(); end
if nargin < 3 || isempty(centro),  centro  = P.centro; end
if nargin < 4 || isempty(tamanho), tamanho = 0.10;     end

if iscell(forma)
    tracos = forma;
else
    tracos = formas_basicas(forma, centro, tamanho);
end

% Monta a sequência: home -> (viagem, desce, desenha, sobe) x traços -> home
t = 0; p = P.home; caneta = 0;
atual = P.home;
for k = 1:numel(tracos)
    tr = tracos{k};
    [p, caneta] = anexa(p, caneta, segmento([atual; tr(1,:)], P.v_viagem, P.a_viagem, P.quina, P.dt), 0);
    [p, caneta] = anexa(p, caneta, repmat(tr(1,:), npassos(P.servo_tempo, P.dt), 1), 'desce');
    [p, caneta] = anexa(p, caneta, segmento(tr, P.v_desenho, P.a_desenho, P.quina, P.dt), 1);
    [p, caneta] = anexa(p, caneta, repmat(tr(end,:), npassos(P.servo_tempo, P.dt), 1), 'sobe');
    atual = tr(end,:);
end
[p, caneta] = anexa(p, caneta, segmento([atual; P.home], P.v_viagem, P.a_viagem, P.quina, P.dt), 0);

T.p = p;
T.caneta = caneta;
T.t = (0:size(p,1)-1)' * P.dt;
T.tracos = tracos;
end

% -------------------------------------------------------------------------
function n = npassos(tempo, dt)
n = max(1, round(tempo/dt));
end

function [p, c] = anexa(p, c, novos, estado)
n = size(novos,1);
if ischar(estado)
    rampa = linspace(0, 1, n)';
    if strcmp(estado, 'sobe'), rampa = 1 - rampa; end
    cn = rampa;
else
    cn = estado*ones(n,1);
end
p = [p; novos];
c = [c; cn];
end

function pts = segmento(poli, v, a, quina, dt)
% Percorre a polilinha como o firmware: cada trecho sem quina sai do repouso e para
% no fim, com o perfil s(t) = 3(t/T)^2 - 2(t/T)^3 e T = max(1,5 L/v, raiz(6 L/a)).
d = sqrt(sum(diff(poli).^2, 2));
poli = poli([true; d > 1e-6],:);
pts = zeros(0, 2);
if size(poli,1) < 2, return; end
u = diff(poli) ./ sqrt(sum(diff(poli).^2, 2));
canto = find(sum(u(1:end-1,:).*u(2:end,:), 2) < cosd(quina)) + 1;
ini = [1; canto];  fim = [canto; size(poli,1)];
for k = 1:numel(ini)
    tr = poli(ini(k):fim(k),:);
    s = [0; cumsum(sqrt(sum(diff(tr).^2, 2)))];
    L = s(end);
    n = max(1, ceil(max(1.5*L/v, sqrt(6*L/a))/dt));
    tau = (1:n)'/n;
    si = min(L*(3*tau.^2 - 2*tau.^3), L);
    pts = [pts; interp1(s, tr(:,1), si), interp1(s, tr(:,2), si)]; %#ok<AGROW>
end
end

function tracos = formas_basicas(forma, c, L)
switch lower(forma)
    case 'quadrado'
        h = L/2;
        tracos = {c + [-h -h; h -h; h h; -h h; -h -h]};
    case 'circulo'
        a = linspace(0, 2*pi, 181)';
        tracos = {c + (L/2)*[cos(a) sin(a)]};
    case 'casa'
        % casa vista de cima: "para cima" do desenho = longe da base (+x)
        h = L/2;
        uv = {[-h -h; h -h; h 0.3*h; -h 0.3*h; -h -h], ...            % paredes
              [-1.15*h 0.3*h; 0 1.05*h; 1.15*h 0.3*h], ...             % telhado
              [-0.25*h -h; -0.25*h -0.35*h; 0.15*h -0.35*h; 0.15*h -h], ... % porta
              [0.4*h -0.3*h; 0.8*h -0.3*h; 0.8*h 0.05*h; 0.4*h 0.05*h; 0.4*h -0.3*h]}; % janela
        tracos = cellfun(@(p) [c(1) + p(:,2), c(2) - p(:,1)], uv, 'UniformOutput', false);
    case 'espiral'
        a = linspace(0, 6*pi, 600)';
        r = (L/2) * a/(6*pi);
        tracos = {c + [r.*cos(a) r.*sin(a)]};
    case 'demo'
        % quadrado com um círculo dentro, seguido de uma casa ao lado
        tracos = [formas_basicas('quadrado', c + [0 -0.05], 0.08), ...
                  formas_basicas('circulo',  c + [0 -0.05], 0.056), ...
                  formas_basicas('casa',     c + [0  0.05], 0.08)];
    otherwise
        error('Forma desconhecida: %s', forma);
end
end
