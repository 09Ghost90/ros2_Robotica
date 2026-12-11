function q = motores_para_juntas(qm, P)
% MOTORES_PARA_JUNTAS  Inverso de juntas_para_motores.

q1 = qm(:,1)/P.reducao(1);
switch P.transmissao_cotovelo
    case 'relativo'
        q2 = qm(:,2)/P.reducao(2);
    case 'absoluto'
        q2 = qm(:,2)/P.reducao(2) - q1;
    otherwise
        error('P.transmissao_cotovelo deve ser ''relativo'' ou ''absoluto''.');
end
q = [q1, q2];
end
