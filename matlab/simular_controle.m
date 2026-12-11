function S = simular_controle(T, qd, P)
% SIMULAR_CONTROLE  Simula os dois motores seguindo a trajetória das juntas.
%   Modelo simples por motor (no eixo de saída da caixa do JGB37-520).
%   O controle é simplificado; não é o PID do ESP32:
%     - velocidade de 1ª ordem:  tau * dw/dt = w_cmd - w
%     - saturação em P.motor_rpm_max
%     - controle P + feedforward de velocidade
%     - medição quantizada pelo sensor AS5048A da junta
%   T  : trajetória (gerar_trajetoria)
%   qd : Nx2 ângulos desejados das juntas [rad]
%
%   S.q  : Nx2 ângulos reais das juntas [rad]
%   S.qm : Nx2 ângulos reais dos motores [rad]
%   S.wm : Nx2 velocidades reais dos motores [rad/s]
%   S.p  : Nx2 posição real da caneta [m]
%   S.erro : Nx1 erro de posição da caneta [m]

N  = numel(T.t);
dt = P.dt;

qmd  = juntas_para_motores(qd, P);                 % referência dos motores
wmd  = [gradient(qmd(:,1), dt), gradient(qmd(:,2), dt)];
wmax = P.motor_rpm_max * 2*pi/60;

res = P.sensor_res * P.reducao;                           % resolução do sensor, vista no motor [rad]

qm = zeros(N,2); wm = zeros(N,2);
qm(1,:) = qmd(1,:);                                       % começa alinhado na posição home
for k = 1:N-1
    medido = round(qm(k,:)./res) .* res;
    w_cmd  = wmd(k,:) + P.Kp*(qmd(k,:) - medido);
    w_cmd  = max(min(w_cmd, wmax), -wmax);
    wm(k+1,:) = wm(k,:) + dt/P.motor_tau * (w_cmd - wm(k,:));
    qm(k+1,:) = qm(k,:) + dt*wm(k+1,:);
end

S.qm = qm;
S.wm = wm;
S.q  = motores_para_juntas(qm, P);
S.p  = cinematica_direta(S.q, P);
S.erro = sqrt(sum((S.p - T.p).^2, 2));
S.resolucao_junta = res ./ P.reducao;                     % [rad], em cada junta
end
