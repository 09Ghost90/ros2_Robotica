function mdl = criar_modelo_plotter(P, mdl)
% CRIAR_MODELO_PLOTTER  Monta o modelo Simulink do braço plotter e salva em .slx.
%   Usa só blocos da biblioteca padrão do Simulink (não precisa de Simscape).
%   As variáveis P, traj_xy, traj_caneta e qm0 precisam estar no workspace
%   base quando o modelo roda (o script plotter_simulink.m cuida disso).
%
%   Fluxo do sinal:
%     Trajetória (x,y) -> Cinemática inversa -> Juntas->Motores (redução 3:1)
%     -> Controlador (P + feedforward) -> Motores (1ª ordem + saturação)
%     -> Encoder (sensor AS5048A quantizado, realimenta o controlador)
%     -> Motores->Juntas -> Cinemática direta -> caneta (x,y) real

if nargin < 2, mdl = 'plotter_simulink'; end

if bdIsLoaded(mdl), close_system(mdl, 0); end
if exist([mdl '.slx'], 'file'), delete([mdl '.slx']); end
new_system(mdl);
open_system(mdl);

% ---------------- cores por função ----------------
azul    = '[0.80 0.90 1.00]';
laranja = '[1.00 0.88 0.75]';
verde   = '[0.82 0.95 0.82]';
cinza   = '[0.90 0.90 0.90]';

% ---------------- blocos ----------------
% coluna 1: trajetória
add('simulink/Sources/From Workspace', 'Trajetoria (x,y)', [30 100 140 140], ...
    'VariableName', 'traj_xy', 'Interpolate', 'on', ...
    'OutputAfterFinalValue', 'Holding final value', 'BackgroundColor', cinza);
add('simulink/Sources/From Workspace', 'Caneta (servo)', [30 420 140 460], ...
    'VariableName', 'traj_caneta', 'Interpolate', 'on', ...
    'OutputAfterFinalValue', 'Holding final value', 'BackgroundColor', cinza);

% coluna 2: cinemática inversa e transmissão
add('simulink/User-Defined Functions/MATLAB Function', 'Cinematica inversa', [200 90 330 150], ...
    'BackgroundColor', azul);
add('simulink/User-Defined Functions/MATLAB Function', 'Juntas para motores', [380 90 510 150], ...
    'BackgroundColor', azul);

% coluna 3: controlador
add('simulink/Continuous/Derivative', 'Feedforward ddt', [570 40 620 80], 'BackgroundColor', laranja);
add('simulink/Math Operations/Sum', 'Erro', [570 110 600 140], 'Inputs', '+-', ...
    'IconShape', 'round', 'BackgroundColor', laranja);
add('simulink/Math Operations/Gain', 'Kp', [640 105 690 145], 'Gain', 'P.Kp', 'BackgroundColor', laranja);
add('simulink/Math Operations/Sum', 'Soma comando', [730 90 760 120], 'Inputs', '++', ...
    'IconShape', 'round', 'BackgroundColor', laranja);
add('simulink/Discontinuities/Saturation', 'Limite rpm', [800 85 850 125], ...
    'UpperLimit', 'P.motor_rpm_max*2*pi/60', 'LowerLimit', '-P.motor_rpm_max*2*pi/60', ...
    'BackgroundColor', laranja);

% coluna 4: motores (velocidade de 1ª ordem + posição)
add('simulink/Math Operations/Sum', 'Dinamica', [890 90 920 120], 'Inputs', '+-', ...
    'IconShape', 'round', 'BackgroundColor', verde);
add('simulink/Math Operations/Gain', 'Ganho 1 sobre tau', [950 85 1000 125], 'Gain', '1/P.motor_tau', ...
    'BackgroundColor', verde);
add('simulink/Continuous/Integrator', 'Velocidade motor', [1040 85 1080 125], ...
    'InitialCondition', '0', 'BackgroundColor', verde);
add('simulink/Continuous/Integrator', 'Angulo motor', [1130 85 1170 125], ...
    'InitialCondition', 'qm0', 'BackgroundColor', verde);
add('simulink/Discontinuities/Quantizer', 'Encoder', [1000 200 1060 240], ...
    'QuantizationInterval', 'P.sensor_res*P.reducao(1)', ...
    'BackgroundColor', verde);

% coluna 5: volta para as juntas e posição real da caneta
add('simulink/User-Defined Functions/MATLAB Function', 'Motores para juntas', [1230 80 1360 130], ...
    'BackgroundColor', azul);
add('simulink/User-Defined Functions/MATLAB Function', 'Cinematica direta', [1420 80 1550 130], ...
    'BackgroundColor', azul);

% saídas
try
    add('simulink/Sinks/XY Graph', 'Desenho (XY)', [1670 80 1720 130], ...
        'xmin', '0.10', 'xmax', '0.50', 'ymin', '-0.25', 'ymax', '0.25');
catch
    % versões novas do MATLAB não têm esses parâmetros no XY Graph
    add('simulink/Sinks/XY Graph', 'Desenho (XY)', [1670 80 1720 130]);
end
add('simulink/Sinks/Scope', 'Juntas ref x real', [1430 230 1470 280], 'NumInputPorts', '2');
add('simulink/Sinks/Scope', 'Velocidade motores', [1130 300 1170 340]);
add('simulink/Sinks/To Workspace', 'p_real', [1670 170 1740 200], ...
    'VariableName', 'p_real', 'SaveFormat', 'Array');
add('simulink/Sinks/To Workspace', 'q_real', [1430 160 1500 190], ...
    'VariableName', 'q_real', 'SaveFormat', 'Array');
add('simulink/Sinks/To Workspace', 'q_ref', [380 200 450 230], ...
    'VariableName', 'q_ref', 'SaveFormat', 'Array');
add('simulink/Sinks/To Workspace', 'w_motor', [1130 360 1200 390], ...
    'VariableName', 'w_motor', 'SaveFormat', 'Array');
add('simulink/Sinks/To Workspace', 'caneta', [200 425 270 455], ...
    'VariableName', 'caneta', 'SaveFormat', 'Array');

% ---------------- código das MATLAB Functions ----------------
codigo('Cinematica inversa', sprintf([ ...
    'function qd = ik(p)\n' ...
    '%% Cinemática inversa do SCARA (q2 relativo ao elo 1)\n' ...
    'L1 = %.6g; L2 = %.6g; cotovelo = %d;\n' ...
    'x = p(1); y = p(2);\n' ...
    'c2 = (x^2 + y^2 - L1^2 - L2^2) / (2*L1*L2);\n' ...
    'c2 = min(max(c2, -1), 1);\n' ...
    's2 = cotovelo*sqrt(1 - c2^2);\n' ...
    'q2 = atan2(s2, c2);\n' ...
    'q1 = atan2(y, x) - atan2(L2*s2, L1 + L2*c2);\n' ...
    'qd = [q1; q2];\n'], P.L1, P.L2, P.cotovelo));

codigo('Cinematica direta', sprintf([ ...
    'function [p, x, y] = fk(q)\n' ...
    '%% Cinemática direta: posição da ponta da caneta\n' ...
    'L1 = %.6g; L2 = %.6g;\n' ...
    'x = L1*cos(q(1)) + L2*cos(q(1) + q(2));\n' ...
    'y = L1*sin(q(1)) + L2*sin(q(1) + q(2));\n' ...
    'p = [x; y];\n'], P.L1, P.L2));

if strcmp(P.transmissao_cotovelo, 'absoluto')
    j2m = 'qm = r .* [q(1); q(1) + q(2)];   %% motor 2 controla o ângulo absoluto do elo 2\n';
    m2j = 'q1 = qm(1)/r(1);\nq = [q1; qm(2)/r(2) - q1];\n';
else
    j2m = 'qm = r .* [q(1); q(2)];\n';
    m2j = 'q = [qm(1)/r(1); qm(2)/r(2)];\n';
end
codigo('Juntas para motores', sprintf([ ...
    'function qm = j2m(q)\n' ...
    '%% Redução das polias GT2 (20T -> 60T)\n' ...
    'r = [%.6g; %.6g];\n' j2m], P.reducao(1), P.reducao(2)));
codigo('Motores para juntas', sprintf([ ...
    'function q = m2j(qm)\n' ...
    'r = [%.6g; %.6g];\n' m2j], P.reducao(1), P.reducao(2)));

% ---------------- ligações ----------------
liga('Trajetoria (x,y)/1',   'Cinematica inversa/1');
liga('Cinematica inversa/1', 'Juntas para motores/1');
liga('Cinematica inversa/1', 'q_ref/1');
liga('Cinematica inversa/1', 'Juntas ref x real/1');
liga('Juntas para motores/1','Feedforward ddt/1');
liga('Juntas para motores/1','Erro/1');
liga('Feedforward ddt/1',   'Soma comando/1');
liga('Erro/1',               'Kp/1');
liga('Kp/1',                 'Soma comando/2');
liga('Soma comando/1',       'Limite rpm/1');
liga('Limite rpm/1',         'Dinamica/1');
liga('Dinamica/1',           'Ganho 1 sobre tau/1');
liga('Ganho 1 sobre tau/1',              'Velocidade motor/1');
liga('Velocidade motor/1',   'Angulo motor/1');
liga('Velocidade motor/1',   'Dinamica/2');
liga('Velocidade motor/1',   'Velocidade motores/1');
liga('Velocidade motor/1',   'w_motor/1');
liga('Angulo motor/1',       'Encoder/1');
liga('Encoder/1',            'Erro/2');
liga('Angulo motor/1',       'Motores para juntas/1');
liga('Motores para juntas/1','Cinematica direta/1');
liga('Motores para juntas/1','q_real/1');
liga('Motores para juntas/1','Juntas ref x real/2');
liga('Cinematica direta/1',  'p_real/1');
liga('Cinematica direta/2',  'Desenho (XY)/1');
liga('Cinematica direta/3',  'Desenho (XY)/2');
liga('Caneta (servo)/1',     'caneta/1');

% ---------------- configuração da simulação ----------------
set_param(mdl, 'Solver', 'ode4', 'FixedStep', '0.001', 'StopTime', 'Tfinal', ...
    'ReturnWorkspaceOutputs', 'on');

save_system(mdl);

% ---------------- funções auxiliares (aninhadas) ----------------
    function add(lib, nome, pos, varargin)
        add_block(lib, [mdl '/' nome], 'Position', pos, varargin{:});
    end

    function liga(de, para)
        add_line(mdl, de, para, 'autorouting', 'on');
    end

    function codigo(nome, texto)
        rt = sfroot;
        ch = rt.find('-isa', 'Stateflow.EMChart', 'Path', [mdl '/' nome]);
        ch.Script = texto;
    end
end
