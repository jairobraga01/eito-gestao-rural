import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/dia_a_dia.dart';
import 'package:eito_gestao_rural/dados/recibo_venda.dart';
import 'package:eito_gestao_rural/widgets/tela_escura.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> espera() => Future<void>.delayed(const Duration(milliseconds: 60));

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
    await Db.salvarPropriedade({'nome': 'Fazenda'});
    await espera();
  });
  tearDown(Db.encerrar);

  Future<int> pasto(String nome, {num? area, num? cap}) =>
      Db.inserir('piquetes', {'propriedade_id': Db.pid, 'nome': nome, 'area': area, 'capacidade': cap});
  Future<int> animal(String brinco, {int? piquete, String cat = 'Boi', String? nasc = '2023-01-01'}) => Db.inserir('animais', {
        'propriedade_id': Db.pid,
        'brinco': brinco,
        'status': 'Ativo',
        'sexo': 'M',
        'categoria': cat,
        'raca': 'Nelore',
        'nascimento': nasc,
        'piquete_id': piquete,
      });

  test('fazenda de exemplo cria, abre e apaga sem mexer na de verdade', () async {
    final real = Db.pid;
    await animal('1');
    await criarFazendaExemplo(agora: DateTime(2026, 12, 24));
    await espera();
    expect(Db.pid, isNot(real));
    expect(Db.prop.value?['nome'], nomeFazendaExemplo);
    final animais = Db.registros('animais').where((a) => a['propriedade_id'] == Db.pid);
    expect(animais.length, 40);
    expect(Db.registros('pesagens').length, 80);
    expect(Db.registros('saidas').where((s) => s['propriedade_id'] == Db.pid).length, 1);
    // Criar de novo só abre a mesma.
    final id = Db.pid;
    await criarFazendaExemplo();
    expect(Db.pid, id);
    expect(await apagarFazendaExemplo(), isTrue);
    await espera();
    expect(fazendaExemplo(), isNull);
    expect(Db.registros('animais').map((a) => a['brinco']), ['1']);
    expect(Db.registros('diario'), isEmpty);
  });

  test('conferência mostra quem faltou e quem está a mais', () async {
    final p1 = await pasto('P1'), p2 = await pasto('P2');
    final a = await animal('10', piquete: p1), b = await animal('11', piquete: p1), c = await animal('12', piquete: p2);
    await espera();
    final conf = Conferencia(esperadosNoPiquete(p1), [Db.registro('animais', a)!, Db.registro('animais', c)!]);
    expect(conf.faltaram.map((x) => x['id']), [b]);
    expect(conf.aMais.map((x) => x['id']), [c]);
    expect(conf.conferidos, 1);
    await salvarConferencia(p1, conf, data: '2026-12-24');
    await espera();
    final r = doDiario('conferencia').single;
    expect(r['faltaram'], ['11']);
    expect(r['a_mais'], ['12']);
  });

  test('sal: gramas por cabeça por dia entre duas reposições', () async {
    final p = await pasto('P1');
    for (var i = 0; i < 10; i++) {
      await animal('$i', piquete: p);
    }
    await salvarNoDiario('sal', {'data': '2026-12-01', 'piquete_id': p, 'produto': 'Sal mineral', 'kg': 20});
    await salvarNoDiario('sal', {'data': '2026-12-21', 'piquete_id': p, 'produto': 'Sal mineral', 'kg': 25});
    await espera();
    final c = ultimosConsumos().single;
    expect(c.dias, 20);
    expect(c.cabecas, 10);
    expect(c.gramas, 100); // 20 kg ÷ 10 cab ÷ 20 dias
    expect(c.situacao, 'ok');
  });

  test('manutenção atrasada e seguro vencendo', () async {
    await salvarNoDiario('manutencao', {'data': '2026-12-01', 'item': 'Cerca', 'prazo': '2026-12-10', 'feito': false});
    await salvarSeguro({'tipo': 'Gado', 'fim': '2027-01-10'});
    await salvarSeguro({'tipo': 'Máquinas', 'fim': '2027-06-10'});
    await espera();
    final m = manutencoes(feitas: false).single;
    expect(manutencaoAtrasada(m, '2026-12-24'), isTrue);
    await marcarManutencao(m, true, data: '2026-12-24');
    await espera();
    expect(manutencoes(feitas: false), isEmpty);
    expect(segurosVencendo('2026-12-24').map((s) => s['tipo']), ['Gado']);
    expect(diasParaVencer(seguros().first, '2026-12-24'), 17);
  });

  test('ficha do animal pelo WhatsApp traz peso, ganho, vacinas e mãe', () async {
    final mae = await animal('5', cat: 'Vaca');
    final id = await Db.inserir('animais', {
      'propriedade_id': Db.pid, 'brinco': '50', 'status': 'Ativo', 'sexo': 'F', 'categoria': 'Bezerra',
      'raca': 'Nelore', 'nascimento': '2026-06-01', 'mae_id': mae,
    });
    await Db.lancarPesagens([
      {'animal_id': id, 'data': '2026-10-01', 'peso': 120},
      {'animal_id': id, 'data': '2026-11-01', 'peso': 151},
    ]);
    await Db.lancarSanidade([id], {'data': '2026-11-05', 'tipo': 'Vacina', 'produto': 'Brucelose'});
    await espera();
    final t = textoFichaAnimal(Db.registro('animais', id)!, hoje: '2026-12-24', fazenda: 'Fazenda');
    expect(t, contains('brinco 50'));
    expect(t, contains('151 kg em 01/11/2026'));
    expect(t, contains('Ganho: 1,000 kg/dia'));
    expect(t, contains('Brucelose'));
    expect(t, contains('Mãe: brinco 5'));
  });

  test('ano x ano compara até o mesmo dia', () async {
    await Db.inserir('chuvas', {'propriedade_id': Db.pid, 'data': '2026-03-01', 'mm': 50});
    await Db.inserir('chuvas', {'propriedade_id': Db.pid, 'data': '2025-03-01', 'mm': 40});
    await Db.inserir('chuvas', {'propriedade_id': Db.pid, 'data': '2025-12-30', 'mm': 99});
    await espera();
    final l = compararAnos(2026, hoje: '2026-12-24');
    final chuva = l.firstWhere((x) => x.rotulo == 'Chuva');
    expect(chuva.atual, 50);
    expect(chuva.anterior, 40); // 30/12 do ano passado fica de fora
    expect(chuva.variacao, 25);
  });

  test('animais esquecidos: sem pesar, sem pasto, sem vacina e sem dados', () async {
    await pasto('P1');
    final a = await animal('1');
    final b = await Db.inserir('animais', {'propriedade_id': Db.pid, 'brinco': '2', 'status': 'Ativo'});
    final novo = await animal('3', nasc: '2026-12-01', cat: 'Bezerro');
    await Db.lancarPesagens([{'animal_id': a, 'data': '2026-12-01', 'peso': 400}]);
    await espera();
    final e = animaisEsquecidos(hoje: '2026-12-24');
    expect(e.semPesar.map((x) => x['id']), [b]);
    expect(e.semPasto.map((x) => x['id']).toSet(), {a, b, novo});
    expect(e.semVacina.map((x) => x['id']).toSet(), {a, b});
    expect(e.semDados.single.$2, ['sexo', 'nascimento', 'raça', 'categoria']);
  });

  test('ponto: chegou e saiu, horas do mês', () async {
    await baterPonto('João', agora: DateTime(2026, 12, 23, 7, 0));
    await espera();
    expect(await baterPonto('João', agora: DateTime(2026, 12, 23, 16, 30)), 'saida');
    await baterPonto('João', agora: DateTime(2026, 12, 24, 7, 0));
    await espera();
    final r = resumoPonto('2026-12').single;
    expect(r.dias.length, 2);
    expect(r.minutos, 570);
    expect(r.abertos, 1);
    expect(textoPonto('2026-12'), contains('João: 2 dia(s), 9h30 (1 sem saída)'));
  });

  test('bezerro enjeitado: ganho desde que foi marcado', () async {
    final id = await animal('7', cat: 'Bezerro');
    await Db.lancarPesagens([
      {'animal_id': id, 'data': '2026-11-01', 'peso': 40},
      {'animal_id': id, 'data': '2026-12-01', 'peso': 70},
    ]);
    await marcarEnjeitado(id, desde: '2026-11-05', criacao: 'Mamadeira');
    await espera();
    expect(enjeitados().single['criacao'], 'Mamadeira');
    final p = pesoDoEnjeitado(enjeitados().single);
    expect(p.inicio, 40);
    expect(p.atual, 70);
    expect(p.gmd, 1);
    await desmarcarEnjeitado(id);
    await espera();
    expect(enjeitados(), isEmpty);
  });

  test('quantos cabem: folga dos pastos em cabeças', () async {
    final p = await pasto('P1', area: 10, cap: 1.0);
    await pasto('Sem área');
    await animal('1', piquete: p); // Boi sem pesagem = 450 kg = 1 UA
    await espera();
    final f = folgaDosPastos();
    expect(f.firstWhere((x) => x.piquete['id'] == p).folgaUa, 9);
    expect(cabecasQueCabem(f, 225), 18); // 9 UA × 450 ÷ 225
  });

  test('recado some depois de lido; quem escreveu não vê como novo', () async {
    Db.autor = (uid: 'dono', nome: 'Jairo');
    await salvarNoDiario('recado', {'data': '2026-12-24', 'texto': 'Vacinar amanhã'});
    await espera();
    expect(recadosNaoLidos('dono', hoje: '2026-12-24'), isEmpty);
    final r = recadosNaoLidos('peao1', hoje: '2026-12-24').single;
    await marcarRecadoLido(r, 'peao1', 'Zé');
    await espera();
    expect(recadosNaoLidos('peao1', hoje: '2026-12-24'), isEmpty);
    Db.autor = null;
  });

  test('valor do rebanho pelo peso e mês a mês', () async {
    final id = await animal('1');
    await Db.lancarPesagens([{'animal_id': id, 'data': '2026-12-01', 'peso': 600}]);
    await espera();
    final v = valorDoRebanho(300, data: '2026-12-24');
    expect(v.cabecas, 1);
    expect(v.arrobas, 20);
    expect(v.valor, 6000);
    final m = valorMesAMes(300, meses: 3, hoje: '2026-12-24');
    expect(m.map((x) => x.data), ['2026-10-31', '2026-11-30', '2026-12-24']);
    expect(m.first.valor, 450 / 30 * 300); // sem pesagem até lá: peso típico do boi
  });

  test('GTA do embarque', () {
    expect(situacaoGta(3, null), isNull);
    expect(situacaoGta(30, 30), startsWith('Bateu'));
    expect(situacaoGta(28, 30), startsWith('Faltam 2'));
    expect(situacaoGta(31, 30), startsWith('Passou 1'));
  });

  test('recibo assinado leva as imagens', () {
    final h = htmlRecibo({'valor_total': 10.0}, assinaturas: {'Comprador': 'AAAA'});
    expect(h, contains('data:image/png;base64,AAAA'));
    expect(h, contains('Vendedor'));
  });

  test('tela escura: a matriz desfaz a si mesma (fotos ficam normais)', () {
    List<double> aplica(List<double> c) => [
          for (var r = 0; r < 3; r++)
            matrizTelaEscura[r * 5] * c[0] + matrizTelaEscura[r * 5 + 1] * c[1] + matrizTelaEscura[r * 5 + 2] * c[2] + matrizTelaEscura[r * 5 + 4],
        ];
    for (final cor in [
      [0.0, 156.0, 59.0],
      [200.0, 30.0, 30.0],
      [245.0, 248.0, 243.0],
    ]) {
      final volta = aplica(aplica(cor));
      for (var i = 0; i < 3; i++) {
        expect(volta[i], closeTo(cor[i], 2));
      }
    }
    // Branco vira preto.
    expect(aplica([255, 255, 255]).every((x) => x.abs() < 1), isTrue);
  });
}
