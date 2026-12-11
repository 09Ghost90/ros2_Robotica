function qm = juntas_para_motores(q, P)
% JUNTAS_PARA_MOTORES  Ângulo no eixo de saída de cada motor (antes da correia).
%   q  : Nx2 [q1 q2] ângulos das juntas [rad]
%   qm : Nx2 ângulos dos motores [rad]

switch P.transmissao_cotovelo
    case 'relativo'
        qm = [q(:,1)*P.reducao(1), q(:,2)*P.reducao(2)];
    case 'absoluto'
        qm = [q(:,1)*P.reducao(1), (q(:,1) + q(:,2))*P.reducao(2)];
    otherwise
        error('P.transmissao_cotovelo deve ser ''relativo'' ou ''absoluto''.');
end
end
