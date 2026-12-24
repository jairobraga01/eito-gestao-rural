// Agenda Sanitária do Pecuarista: o que a lei manda (brucelose, atualização do
// rebanho, PNIB) e as boas práticas de manejo sanitário do gado de corte mês a
// mês (vermífugo estratégico, clostridioses, raiva, reprodutivas, carrapato e
// mosca), com o checklist do fim do mês. As boas práticas seguem o calendário
// do Brasil Central (seca de maio a setembro, águas de outubro a abril);
// confira com o veterinário. Mesmo formato da Agenda Fiscal
// (calendario_fiscal.dart): PDF, site (web/agenda-sanitaria.html) e avisos.
import 'calendario_fiscal.dart';
import 'fiscal.dart' show TemaNorma;

const _s = TemaNorma.sanitario;

/// Prazos sanitários do ano: os oficiais e as boas práticas, em ordem de data.
List<PrazoDoAno> calendarioSanitario(int ano) {
  final a = ano;
  const rec = Fonte.recomendada;
  return [
    for (final p in prazosOficiaisDoAno(ano))
      if (p.tema == TemaNorma.sanitario) p,
    PrazoDoAno('$a-01-20', 'Carrapato e mosca-dos-chifres no pico das águas',
        'Conte as fêmeas de carrapato (trate acima de 20 por lado) e a mosca (acima de 200 por animal). '
            'Troque o princípio ativo só com o resultado do teste de resistência (biocarrapaticidograma).',
        _s, fonte: rec),
    PrazoDoAno('$a-02-20', 'Bezerros de 4 meses: clostridioses',
        'Primeira dose da vacina contra clostridioses (carbúnculo, gangrena, botulismo) e reforço 30 dias depois.',
        _s, fonte: rec),
    PrazoDoAno('$a-03-20', 'Fim da estação de monta: diagnóstico de gestação',
        'Toque ou ultrassom 30 a 60 dias depois da última cobertura; separe as vazias para descarte ou ressincronização.',
        _s, fonte: rec),
    PrazoDoAno('$a-04-30', 'Desmama: vacinas e vermífugo dos bezerros',
        'Reforço de clostridioses, vermífugo e, onde há surto, vacina de raiva. Pese e registre o peso à desmama no Eito.',
        _s, fonte: rec),
    PrazoDoAno('$a-05-10', 'Vermífugo estratégico 1/3 (início da seca)',
        'Esquema 5-7-9: maio, julho e setembro, quando os vermes estão nos animais e não no pasto.', _s, fonte: rec),
    PrazoDoAno('$a-05-20', 'Vacina anual contra a raiva',
        'Todo o rebanho a partir de 3 meses nas regiões com morcego hematófago (obrigatória em focos, conforme o estado).',
        _s, fonte: rec),
    PrazoDoAno('$a-07-10', 'Vermífugo estratégico 2/3', 'Meio da seca. Use princípio ativo diferente da dose de maio.',
        _s, fonte: rec),
    PrazoDoAno('$a-08-15', 'Touros: exame andrológico',
        '60 dias antes da estação de monta. Touro reprovado sai da monta; confira também cascos e escore.', _s, fonte: rec),
    PrazoDoAno('$a-08-30', 'Matrizes: vacinas reprodutivas (IBR, BVD e leptospirose)',
        '30 a 60 dias antes da estação de monta, com reforço conforme a bula. Novilhas tomam duas doses.', _s, fonte: rec),
    PrazoDoAno('$a-09-10', 'Vermífugo estratégico 3/3 (fim da seca)', 'Última dose do esquema 5-7-9.', _s, fonte: rec),
    PrazoDoAno('$a-10-15', 'Início das águas: controle estratégico do carrapato',
        'Três a cinco tratamentos com intervalo de 21 dias no começo das chuvas quebram o ciclo do ano.', _s, fonte: rec),
    PrazoDoAno('$a-11-01', 'Começa a estação de monta / IATF',
        'Matrizes com escore 3 ou mais, vacinas reprodutivas em dia e touros aprovados. Protocolos no Modo Inseminação.',
        _s, fonte: rec),
    PrazoDoAno('$a-12-15', 'Clostridioses: dose anual do rebanho',
        'Uma dose por ano em todos os animais; aproveite o manejo para conferir o estoque de vacinas e a geladeira.',
        _s, fonte: rec),
  ]..sort((x, y) => x.data.compareTo(y.data));
}

const checklistSanitario = [
  ItemChecklist('vacinas', 'Vacinas e remédios lançados', 'Cada dose dada no mês registrada no Eito, com lote e validade.'),
  ItemChecklist('brucelose', 'Bezerras de 3 a 8 meses vacinadas', 'Brucelose com veterinário cadastrado; guarde o atestado.'),
  ItemChecklist('carencia', 'Carência conferida antes de vender', 'Nenhum animal em carência de remédio vai para o abate.'),
  ItemChecklist('mortes', 'Mortes com causa registrada', 'Causa, idade e foto ou laudo; mortes em série: chame o veterinário.'),
  ItemChecklist('geladeira', 'Vacinas guardadas de 2 °C a 8 °C', 'Termômetro da geladeira conferido e vacinas vencidas descartadas.'),
  ItemChecklist('parasitas', 'Carrapato e mosca contados', 'Contagem em 10 animais por lote; tratar só quando passar do limite.'),
  ItemChecklist('gta', 'GTAs e saldo do rebanho no órgão do estado', 'Entradas e saídas com GTA; saldo igual ao do app.'),
];

const agendaSanitariaDef = Agenda(
  id: 'sanitaria',
  titulo: 'Agenda Sanitária do Pecuarista',
  lema: 'Rebanho sadio, porteira aberta',
  assuntos: 'Brucelose, raiva, clostridioses, vermífugo, reprodutivas, carrapato, PNIB e GTA',
  prazos: calendarioSanitario,
  checklist: checklistSanitario,
  arquivo: 'agenda-sanitaria',
  pagina: 'agenda-sanitaria.html',
);
