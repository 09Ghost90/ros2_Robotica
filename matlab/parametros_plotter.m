function P = parametros_plotter()
% PARAMETROS_PLOTTER  Parâmetros do braço plotter (SCARA de 2 elos).
%   Unidades em SI (m, rad, s). As medidas são as do firmware do ESP32
%   (geometry.h, robot_solver.h e board.h): mudou lá, muda aqui.

% --- Geometria (geometry.h) ---------------------------------------------------
P.L1 = 0.31;            % elo 1: eixo do ombro -> eixo do cotovelo [m]
P.L2 = 0.1555;          % elo 2: eixo do cotovelo -> ponta da caneta [m] (provisório no firmware)

% Folha A3 vista do robô. x = afastando do ombro, y = para a esquerda
P.dist_x  = 0.153;      % ombro -> borda da folha perto do robô [m]
P.dist_y  = 0.21;       % ombro -> borda esquerda da folha [m]
P.folha_x = 0.297;      % profundidade da folha [m]
P.folha_y = 0.42;       % largura da folha [m]

% Limites das juntas (calculados pelo firmware ao ligar)
P.q1_lim = deg2rad([-40.1 40.1]);    % ombro
P.q2_lim = deg2rad([-170  170]);     % cotovelo (relativo ao elo 1)

% Lado do cotovelo na cinemática inversa: +1 (anti-horário) ou -1
P.cotovelo = +1;

% --- Transmissão ----------------------------------------------------------------
P.reducao = [60/20, 60/20];          % polias GT2 20T (motor) -> 60T (junta): 3:1
%   'absoluto' : o motor 2 gira com q1 + q2 (é o que o firmware usa: ELBOW_COUPLED)
%   'relativo' : o motor 2 gira só com q2
P.transmissao_cotovelo = 'absoluto';

% --- Motores JGB37-520 (estimativas: conferir com o modelo exato) ------------------
P.motor_rpm_max = 70;                % rpm na saída da caixa
P.motor_tau     = 0.04;              % constante de tempo mecânica [s]

% --- Sensor das juntas: AS5048A, 14 bits -------------------------------------------
P.sensor_res = 2*pi/2^14;            % resolução na junta [rad] (0,022 graus)

% --- Controle simplificado: P + feedforward de velocidade ---------------------------
%   Não é o PID do ESP32 (que também compensa a zona morta dos motores).
P.Kp = 25;                           % ganho proporcional [1/s]

% --- Caneta (servo) -------------------------------------------------------------------
P.servo_tempo  = 0.25;               % tempo para subir ou descer [s]
P.caneta_curso = 0.014;              % curso vertical [m] (só visual)

% --- Trajetória (robot_solver.h) ---------------------------------------------------------
P.v_desenho = 0.03;                  % velocidade máxima desenhando [m/s]
P.a_desenho = 0.01;                  % aceleração máxima desenhando [m/s^2]
P.v_viagem  = 0.05;                  % velocidade máxima com a caneta levantada [m/s]
P.a_viagem  = 0.03;                  % aceleração máxima com a caneta levantada [m/s^2]
P.quina     = 30;                    % para nos cantos acima deste ângulo [graus]
P.dt        = 0.005;                 % passo de simulação [s]
P.home      = [P.dist_x + P.folha_x/2, 0];   % começo e fim: centro da folha [m]

% Centro das formas prontas: um pouco à esquerda, onde o cotovelo +1 alcança tudo.
% O robô real troca o lado do cotovelo no meio do traço; esta simulação usa um lado só.
P.centro    = [0.30 0.07];           % [m]

% --- Base (só para desenho) ----------------------------------------------------------------
P.base_lado   = 0.18;
P.base_altura = 0.145;
P.base_frente = 0.05;
end
