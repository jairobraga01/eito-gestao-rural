// Folha do mês: prazos do eSocial, do FGTS e do DARF, folha pronta para o
// contador, guias lidas da foto, contrato curto e custo real do funcionário.
//
// Regras conferidas em 26/12/2026:
// - eSocial: dia 15 do mês seguinte; sem expediente, vai para o próximo dia útil (manual MOS S-1.3).
// - FGTS e DARF da DCTFWeb: dia 20 do mês seguinte; sem expediente, antecipam (ADE Corat nº 95/2026, art. 13).
// - 13º: folha no eSocial, DCTFWeb e DARF até 20 de dezembro.
// - Contrato por pequeno prazo: até 2 meses em 1 ano (Lei nº 5.889/1973, art. 14-A).
import '../util/util.dart' show semAcento;
import 'calendario_fiscal.dart';
import 'contas_extras.dart' show lerBoleto;
import 'db.dart';
import 'dia_a_dia.dart' show ResumoPonto, horasEMinutos, resumoPonto;
import 'funcionarios.dart';
import 'reforma_2027.dart' show decisoesFiscais;

String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);
int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double _n(Object? v) => v is num ? v.toDouble() : 0;
String _dois(int n) => n.toString().padLeft(2, '0');
String _iso(DateTime d) => '${d.year}-${_dois(d.month)}-${_dois(d.day)}';
String _br(String iso) => iso.length < 10 ? iso : '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}';
String _esc(Object? v) => _t(v).replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
String _nome(Object? v) => semAcento(_t(v)).trim().replaceAll(RegExp(r'\s+'), ' ');
String _r(double v) {
  final s = v.abs().toStringAsFixed(2).split('.');
  final i = s[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => '.');
  return '${v < 0 ? '-' : ''}R\$ $i,${s[1]}';
}

int _diasEntre(String de, String ate) {
  final a = DateTime.parse(de), b = DateTime.parse(ate);
  return DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}

// ---------- Aviso do prazo no início do app ----------

/// Empregado de carteira assinada ou contrato curto: quem obriga a folha.
bool get temEmpregado => funcionarios(soAtivos: true).any((f) => vinculoDe(f) == vinculoCarteira || f['contrato_curto'] == true);

class AvisoFolha {
  AvisoFolha(this.itens, this.prazo, this.dias);

  /// O que vence no mesmo dia.
  final List<ItemChecklist> itens;
  final String prazo;

  /// Dias até o prazo; negativo quando já passou.
  final int dias;

  String get texto {
    final n = [for (final i in itens) i.titulo], um = n.length == 1;
    final quais = um ? n.single : '${n.sublist(0, n.length - 1).join(', ')} e ${n.last}';
    return '$quais: ${switch (dias) {
      < 0 => '${um ? 'venceu' : 'venceram'} em ${_br(prazo).substring(0, 5)}',
      0 => '${um ? 'vence' : 'vencem'} hoje',
      1 => '${um ? 'vence' : 'vencem'} amanhã',
      _ => '${um ? 'vence' : 'vencem'} em ${_br(prazo).substring(0, 5)}',
    }}';
  }
}

/// O prazo da folha mais perto, de 5 dias antes até 10 depois, enquanto não for
/// marcado como feito. O que ainda vai vencer vem antes do que já passou.
AvisoFolha? avisoFolha(String hoje) {
  if (!temEmpregado) return null;
  final h = DateTime.parse(hoje), ant = DateTime(h.year, h.month - 1);
  final porPrazo = <String, List<ItemChecklist>>{};
  for (final (ano, mes) in [(ant.year, ant.month), (h.year, h.month)]) {
    final feitos = checklistFeitos(ano), ignorados = checklistIgnorados(ano);
    for (final i in itensDoMes(checklistMensal, mes)) {
      final prazo = i.prazo?.call(ano, mes);
      if (prazo == null || ignorados.contains(i.id) || feitos.contains(chaveChecklist(mes, i.id))) continue;
      final dias = _diasEntre(hoje, prazo);
      if (dias <= 5 && dias >= -10) (porPrazo[prazo] ??= []).add(i);
    }
  }
  final prazos = porPrazo.keys.toList()..sort();
  if (prazos.isEmpty) return null;
  final p = prazos.where((x) => x.compareTo(hoje) >= 0).firstOrNull ?? prazos.last;
  return AvisoFolha(porPrazo[p]!, p, _diasEntre(hoje, p));
}

// ---------- Folha pronta para o contador ----------

class LinhaFolha {
  LinhaFolha(this.funcionario, this.mes, this.ponto);
  final Reg funcionario;
  final MesFuncionario mes;
  final ResumoPonto? ponto;

  /// Pagamentos do mês por tipo (Salário, Adiantamento, 13º salário...).
  final pagos = <String, double>{};

  String get nome => _t(funcionario['nome']);
  bool get mensal => funcionario['forma'] != 'Diária';

  /// "Salário: R$ 2.000,00", uma informação por linha.
  List<(String, String)> get detalhes => [
        if (mes.devido > 0) (mensal ? 'Salário' : trabalhoDe(funcionario), _r(mes.devido)),
        if (mes.dias > 0) (_medida(vinculoDe(funcionario)), _qtd(mes.dias)),
        if (ponto case final p?)
          ('Ponto', '${p.dias.length} dia(s), ${horasEMinutos(p.minutos)}${p.abertos > 0 ? ' (${p.abertos} sem saída)' : ''}'),
        for (final e in pagos.entries) (e.key == 'Adiantamento' ? 'Vales' : '${e.key} (pago)', _r(e.value)),
      ];
}

String _medida(String vinculo) => switch (vinculo) { vinculoHorista => 'Horas', vinculoTarefeiro => 'Tarefas', _ => 'Dias trabalhados' };
String _qtd(double v) => v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(1).replaceAll('.', ',');

class FolhaMes {
  FolhaMes(this.ano, this.mes, this.linhas, this.pontoSemCadastro);
  final int ano, mes;
  final List<LinhaFolha> linhas;

  /// Quem bateu ponto com um nome que não está em Funcionários.
  final List<ResumoPonto> pontoSemCadastro;

  String get titulo => '${nomesMes[mes - 1]} de $ano';
  double get devido => linhas.fold(0, (s, l) => s + l.mes.devido);
  double get pago => linhas.fold(0, (s, l) => s + l.mes.pago);
}

/// Os funcionários da fazenda aberta no mês; prestador de serviço fica fora.
FolhaMes folhaDoMes(int ano, int mes) {
  final m = '$ano-${_dois(mes)}';
  final pontos = {for (final p in resumoPonto(m)) _nome(p.pessoa): p};
  final linhas = <LinhaFolha>[];
  for (final f in funcionarios()) {
    ResumoPonto? ponto;
    for (final n in [f['nome'], ...(f['nomes_antigos'] as List?) ?? const []]) {
      ponto = pontos.remove(_nome(n)) ?? ponto;
    }
    final l = LinhaFolha(f, contaDoMes(f, m), ponto);
    for (final p in lancamentosDe(_int(f['id'])!)) {
      if (p['tipo'] == diariasTrabalhadas || !_dia(p['data']).startsWith(m)) continue;
      final tipo = _t(p['tipo']);
      l.pagos[tipo] = (l.pagos[tipo] ?? 0) + _n(p['valor']);
    }
    if (l.mes.devido > 0 || l.pagos.isNotEmpty || ponto != null) linhas.add(l);
  }
  return FolhaMes(ano, mes, linhas, pontos.values.where((p) => !_ehDePrestador(p.pessoa)).toList());
}

bool _ehDePrestador(String nome) => prestadores().any((f) => _nome(f['nome']) == _nome(nome));

/// Prazos da folha do mês, por data: "eSocial 15/01, Guia do FGTS 20/01, DARF da DCTFWeb 20/01".
String prazosDaFolha(int ano, int mes) {
  final l = [
    for (final i in itensDoMes(checklistMensal, mes))
      if (i.prazo case final p?) (p(ano, mes), i.titulo),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final (data, titulo) in l) '$titulo ${_br(data).substring(0, 5)}'].join(', ');
}

String textoFolha(FolhaMes f) {
  final fazenda = _t(Db.prop.value?['nome']);
  return [
    '*Folha de ${f.titulo}*${fazenda.isEmpty ? '' : '\n$fazenda'}',
    for (final l in f.linhas)
      ['*${l.nome}* (${vinculoEFuncao(l.funcionario)})', for (final (a, b) in l.detalhes) '$a: $b'].join('\n'),
    if (f.pontoSemCadastro.isNotEmpty)
      [
        '*Ponto de quem não está no cadastro*',
        for (final p in f.pontoSemCadastro) '${p.pessoa}: ${p.dias.length} dia(s), ${horasEMinutos(p.minutos)}',
      ].join('\n'),
    'Prazos: ${prazosDaFolha(f.ano, f.mes)}',
    'Enviado pelo Eito Gestão Rural',
  ].join('\n\n');
}

/// Tabela da folha, usada no PDF dela e no fechamento do mês.
String htmlTabelaFolha(FolhaMes f) {
  if (f.linhas.isEmpty) return '<p><small>Nenhum funcionário com folha neste mês.</small></p>';
  final b = StringBuffer('<table><tr><th>Funcionário</th><th>CPF</th><th>Vínculo</th><th>Admissão</th><th>No mês</th></tr>');
  for (final l in f.linhas) {
    final x = l.funcionario;
    b.write('<tr><td>${_esc(x['nome'])}</td><td>${_esc(x['documento'])}</td><td>${_esc(vinculoEFuncao(x))}</td>'
        '<td>${_br(_dia(x['admissao']))}</td><td>${[for (final (a, v) in l.detalhes) '${_esc(a)}: <b>${_esc(v)}</b>'].join('<br>')}</td></tr>');
  }
  b.write('</table>');
  for (final p in f.pontoSemCadastro) {
    b.write('<p><small>Ponto sem cadastro: ${_esc(p.pessoa)}, ${p.dias.length} dia(s), ${horasEMinutos(p.minutos)}</small></p>');
  }
  return b.toString();
}

String htmlFolha(FolhaMes f) => '''<!DOCTYPE html><html lang="pt-BR"><head><meta charset="utf-8"><title>Folha de ${f.titulo}</title>
<style>body{font-family:Arial,sans-serif;color:#222;margin:24px}h1{color:#283593;margin:0}
table{border-collapse:collapse;width:100%;font-size:12px}td,th{border:1px solid #ccc;padding:4px 6px;text-align:left;vertical-align:top}th{background:#E8EAF6}
small{color:#666}</style></head><body>
<h1>Folha de ${f.titulo}</h1><p><b>${_esc(Db.prop.value?['nome'])}</b> · Eito Gestão Rural</p>
${htmlTabelaFolha(f)}
<p>Prazos: ${_esc(prazosDaFolha(f.ano, f.mes))}</p>
<p><small>Os valores vêm dos lançamentos do app, sem os descontos de INSS e imposto de renda, que o contador calcula.</small></p></body></html>''';

// ---------- Guias (DARF, FGTS e DAE) lidas da foto ----------

class Guia {
  Guia({required this.nome, required this.recebedor, required this.categoria, this.competencia, this.vencimento, this.valor, this.codigo});

  /// "Guia do FGTS", "DARF" ou "DAE do eSocial".
  final String nome;
  final String recebedor, categoria;

  /// mm/aaaa
  final String? competencia;
  final String? vencimento;
  final double? valor;

  /// Linha digitável, para pagar pelo app do banco.
  final String? codigo;

  String get descricao => competencia == null ? nome : '$nome $competencia';
}

final _data = RegExp(r'\b(\d{2})/(\d{2})/(\d{4})\b');
final _dinheiro = RegExp(r'(?<![\d.,])(\d{1,3}(?:\.\d{3})*|\d+),(\d{2})(?!\d)');

/// As [quantos] letras depois de cada vez que [rotulo] aparece.
Iterable<String> _depois(String t, String rotulo, int quantos) =>
    RegExp(rotulo).allMatches(t).map((m) => t.substring(m.end, (m.end + quantos).clamp(0, t.length)));

/// Null quando o texto não é uma guia a pagar (o comprovante de uma guia paga não é).
Guia? lerGuia(String texto) {
  final t = semAcento(texto).toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  if (RegExp(r'comprovante|pagamento (realizado|efetuado|confirmado)|pix (enviado|realizado)').hasMatch(t)) return null;
  final fgts = RegExp(r'\bfgts\b').hasMatch(t) && RegExp(r'fgts digital|\bgfd\b|guia (do|de|para) (recolhimento|fgts)').hasMatch(t);
  final dae = RegExp(r'documento de arrecadacao do esocial|\bdae\b').hasMatch(t);
  final darf = RegExp(r'documento de arrecadacao de receitas federais|\bdarf\b').hasMatch(t);
  if (!fgts && !dae && !darf) return null;

  // Em tabela, a data da apuração vem antes: o vencimento é a mais nova.
  final vencimentos = [
    for (final s in _depois(t, r'vencimento|pag(?:ar|ue|avel)(?: este documento)? ate', 160))
      for (final m in _data.allMatches(s))
        if (DateTime.utc(int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!)).day == int.parse(m[1]!)) '${m[3]}-${m[2]}-${m[1]}',
  ]..sort();

  final linha = RegExp(r'8\d(?:[\s.\-]*\d){46}(?!\d)').firstMatch(texto)?[0]?.replaceAll(RegExp(r'\D'), '');
  var valor = linha == null ? null : lerBoleto(linha)?.valor;
  if (valor == null) {
    final perto = [
      for (final s in _depois(t, r'valor total(?: do documento)?|(?:valor|total)(?: total)? a (?:recolher|pagar)|total da guia', 120)) ..._dinheiro.allMatches(s).take(1),
    ];
    // Sem o rótulo, o total é o maior valor da guia.
    final todos = perto.isNotEmpty ? perto : _dinheiro.allMatches(t).toList();
    for (final m in todos) {
      final v = double.parse('${m[1]!.replaceAll('.', '')}.${m[2]}');
      if (v > (valor ?? 0)) valor = v;
    }
  }

  String? competencia;
  for (final s in _depois(t, r'periodo de apuracao|competencia|mes de referencia', 130)) {
    // "12/2026", "31/12/2026" ou "dezembro/2026": vale o que vier primeiro.
    final m = RegExp('\\b(?:(0[1-9]|1[0-2])|(${nomesMes.map(semAcento).join('|')}))(?: de |[/ ]+)(20\\d{2})\\b').firstMatch(s);
    if (m == null) continue;
    competencia = '${m[1] ?? _dois(nomesMes.indexWhere((n) => semAcento(n) == m[2]) + 1)}/${m[3]}';
    break;
  }

  // O DARF da folha é mão de obra; o do imposto de renda ou do ITR é imposto.
  final daFolha = fgts || dae || RegExp(r'previdenc|segurados|patronal|\b(1082|1099|1138|1646|1170|1176)\b').hasMatch(t);
  return Guia(
    nome: dae ? 'DAE do eSocial' : (darf ? 'DARF${daFolha ? ' da folha' : ''}' : 'Guia do FGTS'),
    recebedor: dae ? 'eSocial' : (darf ? 'Receita Federal' : 'FGTS Digital'),
    categoria: daFolha ? 'Mão de obra' : 'Impostos e taxas',
    competencia: competencia,
    vencimento: vencimentos.lastOrNull,
    valor: valor,
    codigo: linha,
  );
}

// ---------- Contrato curto (pequeno prazo) ----------

/// Último dia do contrato curto: 2 meses desde a admissão, menos os dias que
/// a pessoa já trabalhou assim nos 12 meses anteriores.
String? limiteContratoCurto(Reg f) {
  final adm = DateTime.tryParse(_dia(f['admissao']));
  if (f['contrato_curto'] != true || adm == null) return null;
  final ultimo = DateTime.utc(adm.year, adm.month + 3, 0).day;
  final fim = DateTime.utc(adm.year, adm.month + 2, adm.day > ultimo ? ultimo : adm.day);
  return _iso(fim.subtract(Duration(days: 1 + (_int(f['curto_dias_antes']) ?? 0))));
}

/// Dias que faltam para o limite; negativo quando já passou.
int? diasDoContratoCurto(Reg f, String hoje) {
  final l = limiteContratoCurto(f);
  return l == null ? null : _diasEntre(hoje, l);
}

String textoContratoCurto(Reg f, String hoje) {
  final d = diasDoContratoCurto(f, hoje);
  if (d == null) return 'Contrato curto: preencha a admissão para contar os 2 meses.';
  final l = _br(limiteContratoCurto(f)!);
  if (d < 0) return 'Contrato curto: passou do limite em $l. Pela lei, virou contrato por prazo indeterminado. Fale com o contador.';
  return 'Contrato curto: pode ir até $l (${d == 0 ? 'hoje é o último dia' : 'falta${d == 1 ? '' : 'm'} $d dia${d == 1 ? '' : 's'}'}).';
}

/// Contratos curtos a 10 dias do limite, ou passados dele, o mais urgente primeiro.
List<Reg> contratosCurtosNoFim(String hoje) => [
      for (final f in funcionarios(soAtivos: true))
        if ((diasDoContratoCurto(f, hoje) ?? 99) <= 10) f,
    ]..sort((a, b) => diasDoContratoCurto(a, hoje)!.compareTo(diasDoContratoCurto(b, hoje)!));

// ---------- Custo real do funcionário ----------

/// A última decisão registrada do Funrural foi recolher pela folha?
bool get funruralNaFolha => decisoesFiscais().where((d) => d.tema == 'Funrural: venda ou folha').firstOrNull?.decisao.toLowerCase().contains('folha') ?? false;

class CustoFuncionario {
  CustoFuncionario(this.salario, {required this.naFolha, this.rat = 3});
  final double salario;

  /// Funrural recolhido sobre a folha: soma os 20% do INSS e o RAT.
  final bool naFolha;
  final double rat;

  double get decimo => salario / 12;

  /// O mês de férias já está nos 12 salários; a mais, só o terço.
  double get tercoFerias => salario / 3 / 12;
  double get _base => salario + decimo + tercoFerias;
  double get fgts => _base * 0.08;

  /// Salário-educação (2,5%) e Incra (0,2%).
  double get terceiros => _base * 0.027;
  double get inss => naFolha ? _base * (20 + rat) / 100 : 0;
  double get total => _base + fgts + terceiros + inss;

  /// Para o 13º e o terço de férias não pesarem de uma vez: eles e os encargos deles.
  double get guardar => (decimo + tercoFerias) * total / _base;
}
