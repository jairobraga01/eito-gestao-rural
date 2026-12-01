import 'package:eito_gestao_rural/dados/andrologico.dart';
import 'package:eito_gestao_rural/dados/balanco_rebanho.dart';
import 'package:eito_gestao_rural/dados/codigos_barras.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/importar_animais.dart';
import 'package:eito_gestao_rural/dados/importar_historico.dart';
import 'package:eito_gestao_rural/dados/manejo.dart';
import 'package:eito_gestao_rural/dados/pastejo.dart';
import 'package:eito_gestao_rural/dados/sanidade_oficial.dart';
import 'package:eito_gestao_rural/dados/volumoso.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late int pid;

  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
    pid = Db.pid;
  });

  tearDown(Db.encerrar);

  Future<int> animal(String brinco, String sexo, {String? nascimento, String? categoria, String status = 'Ativo'}) =>
      Db.inserir('animais', {
        'propriedade_id': pid,
        'brinco': brinco,
        'sexo': sexo,
        'status': status,
        'nascimento': nascimento,
        'categoria': categoria,
      });

  test('fila do dia: observar o retorno ao cio de 18 a 24 dias', () async {
    final v = await animal('7', 'F', categoria: 'Vaca');
    await Db.inserir('reproducoes', {'femea_id': v, 'data': '2026-05-25', 'tipo': 'IATF', 'diagnostico': 'Pendente'});
    expect(filaDoDia('2026-06-15').where((i) => i.tipo == TipoFila.cio).single.animalId, v); // 21 dias
    expect(filaDoDia('2026-06-30').where((i) => i.tipo == TipoFila.cio), isEmpty); // 36 dias
  });

  test('brucelose: idade, semestre, prazos e avisos', () async {
    final a = await animal('1', 'F', nascimento: '2026-02-01'); // 4 meses em 15/06
    await animal('2', 'F', nascimento: '2026-04-10'); // 3 meses em 10/07 (2º semestre)
    final c = await animal('3', 'F', nascimento: '2026-01-01');
    await animal('4', 'M', nascimento: '2026-02-01');
    await Db.inserir('sanidade', {'animal_id': c, 'data': '2026-05-02', 'produto': 'Brucelose', 'tipo': 'Vacinação'});
    final s = situacaoBrucelose('2026-06-15');
    expect(s.semestre.nome, '1º semestre de 2026');
    expect(s.semestre.prazoComprovacao, '2026-07-10');
    expect(Semestre(2026, 2).prazoComprovacao, '2027-01-10');
    expect(s.pendentes.single.$1['id'], a);
    expect(s.pendentes.single.$2, '2026-10-01');
    expect(s.vaoEntrar, isEmpty);
    expect(s.vacinadas.single.$1['id'], c);
    expect(ehVacinaBrucelose('Vacina RB51'), isTrue);
    final av = avisosSanidadeOficial('2026-06-25');
    expect(av.any((x) => x.$2.startsWith('Brucelose · 1 bezerra')), isTrue);
    expect(av.any((x) => x.$2 == 'Comprovar a vacinação da brucelose'), isTrue);
    await marcarComprovado(Semestre(2026, 1), true);
    expect(avisosSanidadeOficial('2026-06-25').any((x) => x.$2 == 'Comprovar a vacinação da brucelose'), isFalse);
    await salvarConfigSanidadeOficial({'comprovacao_1': '07-15'});
    expect(Semestre(2026, 1).prazoComprovacao, '2026-07-15');
    expect(raivaObrigatoria('GO'), isFalse);
    expect(raivaObrigatoria('TO'), isNull);
  });

  test('andrológico: validade, apto na estação e touros', () async {
    final t1 = await animal('T1', 'M', categoria: 'Touro');
    await animal('T2', 'M', categoria: 'Touro');
    await animal('V1', 'F', categoria: 'Vaca');
    await lancarAndrologico(t1, {'data': '2025-09-01', 'resultado': 'Apto', 'ce_cm': 36});
    await Db.inserir('estacoes', {'propriedade_id': pid, 'nome': 'EM', 'inicio': '2026-08-01', 'fim': '2026-12-01'});
    expect(proximaEstacao('2026-06-15')!['nome'], 'EM');
    final s = situacaoTouros();
    expect(s.length, 2);
    final st1 = s.firstWhere((x) => x.touro['id'] == t1);
    expect(st1.validoAte, '2026-09-01');
    expect(st1.aptoEm('2026-08-01'), isTrue);
    expect(st1.aptoEm('2026-09-02'), isFalse);
    expect(femeasParaMonta('2026-08-01'), 1);
    expect(filaDoDia('2026-06-15').any((i) => i.titulo.startsWith('Exame andrológico · 1 touro')), isTrue);
  });

  test('balanço do rebanho: entradas, saídas e mudança de faixa fecham', () async {
    await animal('1', 'F', nascimento: '2025-01-10'); // muda de 0-12 para 13-24 no período
    final b = await animal('2', 'M', nascimento: '2026-03-01'); // nasceu no período
    final v = await animal('3', 'M', nascimento: '2020-01-01');
    await Db.registrarSaida({'tipo': 'Venda', 'data': '2026-04-01'}, [v]);
    final bal = balancoRebanho('2026-01-01', '2026-06-30');
    expect(bal.soma((l) => l.inicial), 2);
    expect(bal.soma((l) => l.nascimentos), 1);
    expect(bal.soma((l) => l.vendas), 1);
    expect(bal.soma((l) => l.finalCalc), 2);
    expect(bal.linhas['0-12F']!.inicial, 1);
    expect(bal.linhas['13-24F']!.finalCalc, 1);
    expect(bal.linhas['13-24F']!.mudancaFaixa, 1);
    expect(bal.linhas['0-12F']!.mudancaFaixa, -1);
    expect(bal.linhas['0-12M']!.nascimentos, 1);
    expect(bal.soma((l) => l.mudancaFaixa), 0);
    expect(b, isNotNull);
  });

  test('volumoso: saldo, matéria seca e retiradas', () async {
    final id = await salvarVolumoso({'tipo': 'Silagem de milho', 'toneladas': 300, 'area_ha': 10, 'custo': 45000});
    var v = volumosos().single;
    expect(v.ms, 33);
    expect(v.produtividade, 30);
    expect(v.custoPorTonelada, 150);
    await retirarVolumoso(v, '2026-06-01', 100);
    v = volumosos().single;
    expect(v.saldo, 200);
    expect(estoqueMsToneladas(), closeTo(66, 1e-9));
    await desfazerRetirada(v, 0);
    expect(volumosos().single.saldo, 300);
    expect(id, isNotNull);
  });

  test('mapa de pastejo: dias ocupados por mês', () async {
    final q = await Db.inserir('piquetes', {'propriedade_id': pid, 'nome': 'P1'});
    await Db.inserir('pastagens', {'piquete_id': q, 'data': '2026-05-20', 'tipo': 'Entrada de animais'});
    await Db.inserir('pastagens', {'piquete_id': q, 'data': '2026-06-10', 'tipo': 'Saída de animais'});
    final d = diasOcupadosPorMes(q, '2026-06-15', mesesAte('2026-06-15', quantos: 3));
    expect(d, {'2026-04': 0, '2026-05': 12, '2026-06': 9});
    expect(mapaPastejo('2026-06-15', meses: 3).single.ocupacaoPct, closeTo(21 / (30 + 31 + 30), 1e-9));
  });

  test('código de barras: GTIN do DataMatrix e produto guardado', () async {
    expect(normalizarCodigo('(01)07891234567895(17)271231(10)L123'), '7891234567895');
    expect(normalizarCodigo('7891234567895'), '7891234567895');
    await guardarCodigo('7891234567895', tipo: 'Antiparasitário', produto: 'Ivermectina 1%', dose: '10 ml', carencia: 35);
    final p = produtoDoCodigo('0107891234567895172712311012345')!;
    expect(p['produto'], 'Ivermectina 1%');
    expect(p['carencia'], 35);
  });

  test('importação: colunas de outro aplicativo e histórico', () async {
    const planilha = 'ID Animal;Sexo (M/F);Data Nasc.;Raça/Grupo;Coluna estranha\nA10;F;10/01/2024;Nelore;x\n';
    var c = conferirImportacao(planilha, propriedadeId: pid);
    expect(c.boas.length, 1);
    expect(c.colunasIgnoradas, ['Coluna estranha']);
    c = conferirImportacao('Cod;S\nB1;M\n', propriedadeId: pid, mapaManual: {0: 'brinco', 1: 'sexo'});
    expect(c.boas.length, 1);
    await lembrarColunas({'Cod': 'brinco', 'S': 'sexo'});
    expect(conferirImportacao('Cod;S\nB2;M\n', propriedadeId: pid).boas.length, 1);

    final v = await animal('101', 'F', categoria: 'Vaca');
    await Db.inserir('pesagens', {'animal_id': v, 'data': '2026-01-10', 'peso': 400});
    var h = conferirHistorico(TipoHistorico.pesagens, 'Brinco;Data;Peso (kg)\n101;10/01/2026;400\n101;10/03/2026;430\n999;10/03/2026;300\n');
    expect(h.boas.length, 1);
    expect(h.linhas.where((l) => l.repetida).length, 1);
    expect(h.linhas.where((l) => l.erros.isNotEmpty).length, 1);
    expect(await gravarHistorico(h), 1);
    h = conferirHistorico(TipoHistorico.reproducao, 'Vaca;Data IA;Touro;Resultado\n101;05/11/2025;Bravo;Positivo\n');
    expect(h.erroGeral, isNull);
    expect(h.boas.single.valores['diagnostico'], 'Prenhe');
    expect(h.boas.single.valores['parto_previsto'], Db.partoPrevisto('2025-11-05'));
    expect(dataHistorico('45658'), '2025-01-01');
    expect(conferirHistorico(TipoHistorico.sanidade, 'brinco;data\n101;01/01/2026\n').erroGeral, contains('produto'));
  });
}
