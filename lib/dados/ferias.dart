// Férias de quem tem carteira assinada. Cada 12 meses de trabalho dão direito
// a 30 dias, que têm de ser tirados nos 12 meses seguintes; passou disso, a lei
// manda pagar em dobro (CLT, artigos 130, 134, 135 e 137; conferido em 29/12/2026).
//
// No cadastro do funcionário:
//   ferias      [{inicio, dias, vendidos}]  férias tiradas ou marcadas no Eito
//   ferias_base quantos períodos já estavam quitados antes de usar o Eito
import 'db.dart';
import 'funcionarios.dart';

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : '';
String _iso(DateTime d) => d.toIso8601String().substring(0, 10);
DateTime _data(String iso) => DateTime.utc(int.parse(iso.substring(0, 4)), int.parse(iso.substring(5, 7)), int.parse(iso.substring(8, 10)));

/// Soma anos; 29/02 vira 28/02 no ano comum.
DateTime _maisAnos(DateTime d, int n) {
  final ultimo = DateTime.utc(d.year + n, d.month + 1, 0).day;
  return DateTime.utc(d.year + n, d.month, d.day > ultimo ? ultimo : d.day);
}

/// Dias de cada período (quem faltou sem justificativa mais de 5 vezes tem menos).
const diasDeFerias = 30;

/// Um ano de trabalho e as férias que ele deu.
class PeriodoFerias {
  PeriodoFerias(this.numero, this.de, this.ate, this.limite, this.faltam);

  /// 0 é o primeiro ano de trabalho.
  final int numero;

  /// Ano trabalhado e o último dia para as férias dele TERMINAREM.
  final String de, ate, limite;

  /// Dias ainda não tirados nem marcados.
  final int faltam;

  /// Último dia para começar sem pagar em dobro.
  String get comecarAte => _iso(_data(limite).subtract(Duration(days: faltam - 1)));

  /// O aviso por escrito é 30 dias antes de começar.
  String get avisarAte => _iso(_data(comecarAte).subtract(const Duration(days: 30)));
}

enum SituacaoFerias { semAdmissao, informar, aindaNao, emDia, aTirar, urgente, vencida }

class FeriasDoFuncionario {
  FeriasDoFuncionario(this.funcionario, this.situacao, this.abertos, this.proximoDireito, this.completos);
  final Reg funcionario;
  final SituacaoFerias situacao;

  /// Períodos completos com dias a tirar, do mais antigo para o mais novo.
  final List<PeriodoFerias> abertos;

  /// Quando completa o próximo ano de trabalho.
  final String? proximoDireito;

  /// Anos de trabalho já completos.
  final int completos;

  PeriodoFerias? get primeiro => abertos.firstOrNull;
}

/// Só quem tem carteira assinada e não está em contrato curto (que acerta no fim).
bool temFerias(Reg f) => vinculoDe(f) == vinculoCarteira && f['ativo'] != false && f['contrato_curto'] != true;

/// Férias lançadas, da mais nova para a mais antiga.
List<Reg> feriasLancadas(Reg f) => [
      for (final x in (f['ferias'] as List?) ?? const [])
        if (x is Map && _dia(x['inicio']).isNotEmpty) Map<String, Object?>.from(x),
    ]..sort((a, b) => _t(b['inicio']).compareTo(_t(a['inicio'])));

String fimDasFerias(Reg x) => _iso(_data(_dia(x['inicio'])).add(Duration(days: (_int(x['dias']) ?? 0) - 1)));

FeriasDoFuncionario situacaoFerias(Reg f, String hoje) {
  final a = _dia(f['admissao']);
  if (DateTime.tryParse(a) == null) return FeriasDoFuncionario(f, SituacaoFerias.semAdmissao, const [], null, 0);
  final adm = _data(a), h = _data(hoje);
  var completos = 0;
  while (!_maisAnos(adm, completos + 1).isAfter(h)) {
    completos++;
  }
  final proximo = _iso(_maisAnos(adm, completos + 1));
  if (completos == 0) return FeriasDoFuncionario(f, SituacaoFerias.aindaNao, const [], proximo, 0);
  final base = _int(f['ferias_base']);
  // Mais de um ano completo e nada informado: não dá para saber se já tirou.
  if (base == null && completos >= 2) return FeriasDoFuncionario(f, SituacaoFerias.informar, const [], proximo, completos);

  // Os dias tirados (e os vendidos) quitam primeiro o período mais antigo.
  var usados = 0;
  for (final x in feriasLancadas(f)) {
    usados += (_int(x['dias']) ?? 0) + (_int(x['vendidos']) ?? 0);
  }
  final abertos = <PeriodoFerias>[];
  for (var k = base ?? 0; k < completos; k++) {
    final abate = usados > diasDeFerias ? diasDeFerias : usados;
    usados -= abate;
    if (abate == diasDeFerias) continue;
    abertos.add(PeriodoFerias(k, _iso(_maisAnos(adm, k)), _iso(_maisAnos(adm, k + 1).subtract(const Duration(days: 1))),
        _iso(_maisAnos(adm, k + 2).subtract(const Duration(days: 1))), diasDeFerias - abate));
  }
  if (abertos.isEmpty) return FeriasDoFuncionario(f, SituacaoFerias.emDia, const [], proximo, completos);
  final p = abertos.first;
  final s = p.comecarAte.compareTo(hoje) < 0
      ? SituacaoFerias.vencida
      : _data(p.avisarAte).difference(h).inDays <= 30
          ? SituacaoFerias.urgente
          : SituacaoFerias.aTirar;
  return FeriasDoFuncionario(f, s, abertos, proximo, completos);
}

/// Todos os de carteira assinada, o mais urgente primeiro.
List<FeriasDoFuncionario> feriasDaEquipe(String hoje) {
  const ordem = [
    SituacaoFerias.vencida, SituacaoFerias.urgente, SituacaoFerias.informar, SituacaoFerias.semAdmissao, //
    SituacaoFerias.aTirar, SituacaoFerias.aindaNao, SituacaoFerias.emDia,
  ];
  return [for (final f in funcionarios(soAtivos: true)) if (temFerias(f)) situacaoFerias(f, hoje)]
    ..sort((a, b) {
      final c = ordem.indexOf(a.situacao).compareTo(ordem.indexOf(b.situacao));
      return c != 0 ? c : (a.primeiro?.limite ?? a.proximoDireito ?? '').compareTo(b.primeiro?.limite ?? b.proximoDireito ?? '');
    });
}

/// Vencidas ou perto do prazo de avisar (para o painel).
List<FeriasDoFuncionario> feriasUrgentes(String hoje) => [
      for (final x in feriasDaEquipe(hoje))
        if (x.situacao == SituacaoFerias.vencida || x.situacao == SituacaoFerias.urgente) x,
    ];

/// O que impede de lançar, ou null quando está certo.
String? erroDasFerias(Reg f, String inicio, int? dias, int vendidos) {
  if (dias == null || dias < 5 || dias > diasDeFerias) return 'Informe de 5 a 30 dias.';
  if (vendidos < 0 || vendidos > 10) return 'O funcionário pode vender no máximo 10 dias.';
  if (dias + vendidos > diasDeFerias) return 'Os dias de descanso e os vendidos passam de 30.';
  final a = _dia(f['admissao']);
  if (DateTime.tryParse(a) == null) return 'Preencha a admissão no cadastro.';
  if (_data(inicio).isBefore(_maisAnos(_data(a), 1))) return 'Ele só completa o primeiro ano em ${_br(_iso(_maisAnos(_data(a), 1)))}.';
  final fim = fimDasFerias({'inicio': inicio, 'dias': dias});
  for (final x in feriasLancadas(f)) {
    if (_dia(x['inicio']).compareTo(fim) <= 0 && fimDasFerias(x).compareTo(inicio) >= 0) {
      return 'Já há férias de ${_br(_dia(x['inicio']))} a ${_br(fimDasFerias(x))}.';
    }
  }
  return null;
}

String _br(String iso) => '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}';

/// As férias não começam nos dois dias antes do descanso da semana (domingo).
bool comecaPertoDoDomingo(String inicio) {
  final d = _data(inicio).weekday;
  return d == DateTime.friday || d == DateTime.saturday;
}

Future<void> lancarFerias(Reg f, {required String inicio, required int dias, int vendidos = 0}) =>
    Db.lista('funcionarios', _int(f['id'])!, 'ferias', {'inicio': inicio, 'dias': dias, 'vendidos': vendidos});

Future<void> apagarFerias(Reg f, Reg x) => Db.lista('funcionarios', _int(f['id'])!, 'ferias', x, tirar: true);

/// Quantos períodos já estavam quitados antes do Eito.
Future<void> informarFeriasAntigas(Reg f, int quitados) => Db.atualizar('funcionarios', _int(f['id'])!, {'ferias_base': quitados});

/// Aviso de férias para mandar ou imprimir (30 dias antes, com recibo).
String textoAvisoFerias(Reg f, Reg x, {String fazenda = ''}) => 'AVISO DE FÉRIAS\n\n'
    '${_t(f['nome'])}, suas férias${fazenda.isEmpty ? '' : ' na $fazenda'} serão de ${_br(_dia(x['inicio']))} a ${_br(fimDasFerias(x))} '
    '(${x['dias']} dias${(_int(x['vendidos']) ?? 0) > 0 ? ', com ${x['vendidos']} dias vendidos' : ''}).\n\n'
    'O pagamento sai até 2 dias antes do começo.\n\n'
    'Ciente em ___/___/______   Assinatura: ______________________';
