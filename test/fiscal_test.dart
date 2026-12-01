import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/fiscal.dart';
import 'package:eito_gestao_rural/dados/negocio.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });

  tearDown(Db.encerrar);

  test('Funrural: padrão 1,63% e atualiza quem ainda usa 1,5%', () async {
    expect(funruralPadrao(), 1.63);
    expect(funruralDesatualizado(), isFalse);
    await lembrarAjustesNegocio({'funrural_pct': 1.5});
    await pumpEventQueue();
    expect(funruralDesatualizado(), isTrue);
    await atualizarFunrural();
    await pumpEventQueue();
    expect(funruralPadrao(), 1.63);
  });

  test('agenda: prazos em ordem, datas publicadas e estimadas, marcos da reforma e do PNIB', () {
    final a = agendaFiscal(hoje: '2026-12-01', meses: 14);
    final datas = [for (final p in a) p.data];
    expect(datas, [...datas]..sort());
    expect(datas.first.compareTo('2026-12-01') >= 0, isTrue);
    expect(a.any((p) => p.titulo.startsWith('Começa a cobrança da CBS') && p.data == '2027-01-01'), isTrue);
    expect(a.any((p) => p.titulo.startsWith('PNIB') && p.data == '2027-01-01'), isTrue);
    final irpf2027 = a.firstWhere((p) => p.titulo.startsWith('Imposto de Renda'));
    expect(irpf2027.estimada, isTrue);
    expect(a.where((p) => p.titulo.contains('Comprovar') && p.data == '2027-01-10').length, 1);

    final a26 = agendaFiscal(hoje: '2026-01-02', meses: 11);
    expect(a26.firstWhere((p) => p.titulo.startsWith('Declaração do ITR')).data, '2026-09-30');
    expect(a26.firstWhere((p) => p.titulo.startsWith('Declaração do ITR')).estimada, isFalse);
  });

  test('limites e arquivo das normas', () {
    final s = situacaoFiscal(hoje: '2026-12-01');
    expect(s.contribuinteIbsCbs, isFalse);
    expect(s.obrigadoLcdpr, isFalse);
    expect(normasVigentes.where((n) => n.tema == TemaNorma.impostos), isNotEmpty);
    expect(normasVigentes.where((n) => n.tema == TemaNorma.sanitario), isNotEmpty);
    for (final n in normasVigentes) {
      expect(n.url, startsWith('http'));
    }
    final html = arquivoNormasHtml(hoje: '2026-12-01');
    expect(html, startsWith('<!DOCTYPE html>'));
    expect(html, contains('Portaria SDA/MAPA nº 1.331/2025'));
    expect(html, contains('Ato Conjunto RFB/CGIBS nº 8/2026'));
    expect(html, contains('01/01/2027'));
  });
}
