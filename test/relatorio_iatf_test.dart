import 'dart:io';

import 'package:eito_gestao_rural/dados/custos_iatf.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/importar_animais.dart' show lerCsv;
import 'package:eito_gestao_rural/util/planilha.dart';
import 'package:eito_gestao_rural/dados/iatf.dart';
import 'package:eito_gestao_rural/dados/relatorio_iatf.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });

  tearDown(Db.encerrar);

  test('relatório da IATF com gráficos, custos, fatores e ressincronização', () async {
    final pid = Db.pid;
    await Db.atualizar('propriedades', pid, {'nome': 'Fazenda Exemplo', 'uf': 'GO'});
    final vacas = <int>[];
    for (var i = 1; i <= 40; i++) {
      vacas.add(await Db.inserir('animais', {
        'propriedade_id': pid, 'brinco': i.toString().padLeft(2, '0'), 'sexo': 'F', 'status': 'Ativo',
        'raca': i % 3 == 0 ? 'Cruzada' : 'Nelorada', 'categoria': i % 4 == 0 ? 'Novilha' : 'Vaca',
      }));
    }
    final etapas = [
      {'dia': 0, 'nome': 'Implante + benzoato de estradiol', 'hora': '07:00'},
      {'dia': 8, 'nome': 'Retirada do implante + PGF + eCG + cipionato'},
      {'dia': 10, 'nome': 'IATF'},
    ];
    final p = await Db.salvarProtocolo(
        nome: 'D0-D8-D10', inicio: '2026-12-03', etapas: etapas, femeas: vacas, extras: {'dg_dias': 30, 'veterinario': 'Dr. Paulo'});
    final vazias = <int>[];
    for (var i = 0; i < vacas.length; i++) {
      final id = await Db.inserir('reproducoes', {
        'femea_id': vacas[i], 'data': '2026-12-13', 'tipo': 'IATF', 'protocolo_id': p, 'protocolo': 'D0-D8-D10',
        'touro': i % 2 == 0 ? 'Bravo' : 'Fortaleza', 'inseminador': i % 3 == 0 ? 'Zé' : 'Antônio', 'custo_dose': 35,
        'ecc': [2.5, 3.0, 3.5][i % 3], 'escore_cio': escoresCio[i % 3], 'categoria_ia': i % 4 == 3 ? 'Novilha' : 'Multípara',
        'implante': i == 5 ? 'Perda antecipada' : 'Retirado normal', 'diagnostico': 'Pendente',
      });
      final prenhe = (i * 7) % 10 < 6;
      await Db.lancarDiagnostico(id, prenhe ? 'Prenhe' : 'Vazia', '2027-01-12', sexoFeto: prenhe && i.isEven ? 'Fêmea' : null);
      if (prenhe && i % 9 == 0) await Db.lancarConfirmacao(id, false, '2027-02-11');
      if (!prenhe) vazias.add(vacas[i]);
    }
    final ressinc = await ressincronizar(Db.registro('protocolos', p)!, '2027-01-14');
    for (final v in vazias.take(10)) {
      final id = await Db.inserir('reproducoes', {
        'femea_id': v, 'data': '2027-01-24', 'tipo': 'IATF', 'protocolo_id': ressinc, 'touro': 'Bravo', 'diagnostico': 'Pendente',
      });
      if (v.isEven) await Db.lancarDiagnostico(id, 'Prenhe', '2027-02-23');
    }

    // Orçamento do veterinário (modelo para 50 cabeças) e despesas lançadas.
    await Db.salvarSemen({'touro': 'Bravo', 'preco_dose': 30, 'doses': 20});
    await Db.salvarSemen({'touro': 'Fortaleza', 'preco_dose': 40, 'doses': 20});
    await pumpEventQueue();
    final modelo = orcamentoModelo(50);
    final semenOrc = modelo.firstWhere((i) => i.tipo == 'Sêmen');
    expect(semenOrc.valor, 35); // média das doses cadastradas
    expect(semenOrc.porAnimal, true);
    expect(modelo.firstWhere((i) => i.descricao.startsWith('Seringa de 3')).qtd, 20);
    expect(orcamentoModelo(100).firstWhere((i) => i.descricao.startsWith('Pacote de implante')).qtd, 10);
    await salvarOrcamento(p, 50, modelo);
    await pumpEventQueue();
    final orc = Db.registro('protocolos', p)!;
    // Serviços: 700+250 + 300+250 + 40×50+250 = 3750; materiais 44+17+9+2,75+23 = 95,75.
    expect(custosDoProtocolo(orc).orcado, closeTo(3845.75 + 50 * 35, 0.001));
    expect(textoOrcamento(orc), contains('Total: R\$ 5.595,75'));
    final orcHtml = htmlOrcamento(orc, hoje: '2026-12-01');
    expect(orcHtml, contains('a cotar'));
    final saidaOrc = Platform.environment['ORCAMENTO_IATF_HTML'];
    if (saidaOrc != null) File(saidaOrc).writeAsStringSync(orcHtml);
    expect(await lancarOrcamento(orc, data: '2026-12-13'), 11); // só os com preço, sem o sêmen (vem das doses)
    await pumpEventQueue();
    final d10 = despesasDo(Db.registro('protocolos', p)!).firstWhere((d) => d.descricao.startsWith('Inseminação'));
    expect(d10.qtd, 40); // vacas inseminadas, não as 50 do orçamento
    await salvarDespesas(p, [
      ...despesasDo(Db.registro('protocolos', p)!),
      ItemCustoIatf(fase: 'D0', tipo: 'Hormônios', descricao: 'Implantes e hormônios (nota da revenda)', valor: 1850, data: '2026-12-02'),
    ]);
    await pumpEventQueue();
    final c = custosDoProtocolo(Db.registro('protocolos', p)!);
    // 3350 de serviços (D10 com 40 vacas) + 95,75 de materiais + 1850 de hormônios + 1400 de sêmen das doses.
    expect(c.total, closeTo(3350 + 95.75 + 1850 + 1400, 0.001));
    expect(c.porTipo['Sêmen'], 1400);
    expect(semenUsado(Db.registro('protocolos', p)!).map((x) => (x.$1, x.$2)), [('Bravo', 20), ('Fortaleza', 20)]);

    final html = htmlRelatorioIatf(Db.registro('protocolos', p)!, hoje: '2027-02-25');
    expect(html, contains('Fazenda Exemplo'));
    expect(html, contains('Concepção por fator'));
    expect(html, contains('Bravo'));
    expect(html, contains('Partos previstos por mês'));
    expect(html, contains('Prenhez acumulada da estação'));
    expect(html, contains('Custo por prenhe'));
    expect(html, contains('Custos da inseminação'));
    expect(html, contains('Deslocamento'));
    expect(html, contains('Sêmen das doses usadas'));
    expect('<svg'.allMatches(html).length, greaterThan(5));
    final saida = Platform.environment['RELATORIO_IATF_HTML'];
    if (saida != null) File(saida).writeAsStringSync(html);
  });

  test('planilha modelo de despesas: lê, vira orçamento e despesas', () async {
    final v = await Db.inserir('animais', {'propriedade_id': Db.pid, 'brinco': '01', 'sexo': 'F', 'status': 'Ativo'});
    final p = await Db.salvarProtocolo(nome: 'D0-D8-D10', inicio: '2026-12-03', etapas: const [
      {'dia': 0, 'nome': 'Implante'}, {'dia': 8, 'nome': 'Retirada'}, {'dia': 10, 'nome': 'IATF'},
    ], femeas: [v]);
    await Db.inserir('reproducoes', {'femea_id': v, 'data': '2026-12-13', 'tipo': 'IATF', 'protocolo_id': p, 'diagnostico': 'Pendente'});
    await pumpEventQueue();
    final csv = planilhaParaCsv(File('web/modelos/modelo-despesas-iatf-eito.xlsx').readAsBytesSync())!;
    final prot = Db.registro('protocolos', p)!;
    final (itens, avisos) = lerPlanilhaCustos(prot, lerCsv(csv), hoje: '2026-12-04');
    expect(itens, hasLength(17));
    expect(itens.where((i) => i.valor == 0), hasLength(6)); // 5 hormônios e o sêmen, a cotar
    expect(avisos, hasLength(6));
    final ia = itens.firstWhere((i) => i.descricao.startsWith('Inseminação'));
    expect((ia.fase, ia.tipo, ia.porAnimal, ia.valor, ia.data), ('D10', 'Serviço veterinário', true, 40, '2026-12-13'));
    expect(itens.firstWhere((i) => i.descricao.startsWith('Seringa de 3')).total(0), closeTo(6.75, 0.001));
    final desp = comoDespesas(prot, itens);
    expect(desp, hasLength(11));
    expect(desp.firstWhere((i) => i.descricao.startsWith('Inseminação')).qtd, 1); // 1 vaca inseminada
    // CSV com vírgula decimal, milhar e só o total.
    final (outros, _) = lerPlanilhaCustos(prot, lerCsv('Descrição;Fase;Qtd;Total\nNota da revenda;iatf;1;"1.850,00"\nTOTAL;;;1850\n'));
    expect(outros.single.valor, 1850);
    expect(outros.single.fase, 'D10');
    expect(outros.single.tipo, 'Outros');
    // Prestador/fornecedor: liga ao Cadastro de Fornecedores pelo nome.
    expect(ia.fornecedor, 'Médico veterinário');
    final lageado = await Db.inserir('contatos', {'propriedade_id': Db.pid, 'nome': 'Lageado Agropecuária', 'tipo': 'Fornecedor'});
    await pumpEventQueue();
    final (nf, _) = lerPlanilhaCustos(prot, lerCsv('Descrição;Prestador/Fornecedor;Qtd;Valor unit.\nDIB 0,5;lageado;50;11,01\nECP;Outra loja;2;14,8\n'));
    expect((nf.first.fornecedor, nf.first.contatoId), ('Lageado Agropecuária', lageado));
    expect((nf.last.fornecedor, nf.last.contatoId), ('Outra loja', null));
    await salvarDespesas(p, comoDespesas(prot, nf));
    await pumpEventQueue();
    expect(despesasDo(Db.registro('protocolos', p)!).first.contatoId, lageado);
    expect(htmlRelatorioIatf(Db.registro('protocolos', p)!, hoje: '2026-12-20'), contains('Por prestador/fornecedor'));
  });
}
