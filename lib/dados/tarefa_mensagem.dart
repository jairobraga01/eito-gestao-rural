// Tarefa escrita como uma mensagem: "João, vacinar o lote 3 amanhã" vira a
// tarefa, quem faz e o prazo.
import '../util/util.dart' show br, semAcento;

class TarefaLida {
  const TarefaLida(this.titulo, {this.quem, this.prazo});
  final String titulo;

  /// Nome como está no cadastro.
  final String? quem;

  /// aaaa-mm-dd
  final String? prazo;
}

String _iso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
String _norm(String s) => semAcento(s).toLowerCase();

const _semana = {'segunda': 1, 'terca': 2, 'quarta': 3, 'quinta': 4, 'sexta': 5, 'sabado': 6, 'domingo': 7};

const _antes = r'(?:\s*,)?\s*(?:\b(?:ate|para|pra|no|na|em)\s+)?(?:\b(?:o|a)\s+)?';
final _prazos = RegExp('$_antes(?:'
    r'(?<rel>\bdepois de amanha\b|\bamanha\b|\bhoje\b)'
    r'|\bdia\s+(?<dia>\d{1,2})(?:(?:/|\s+de\s+)(?<mes>\d{1,2}))?(?!\d)'
    r'|(?<!\d)(?<d2>\d{1,2})/(?<m2>\d{1,2})(?:/(?<a2>\d{4}|\d{2}))?(?!\d)'
    r'|(?:\bproxim[oa]\s+)?\b(?<sem>segunda|terca|quarta|quinta|sexta|sabado|domingo)(?:[- ]feira)?\b(?:\s+que vem\b)?'
    r'|\bdaqui (?:a )?(?<n>\d{1,2}) dias?\b'
    r')');

String? _data(RegExpMatch m, DateTime hoje) {
  DateTime mais(int n) => DateTime.utc(hoje.year, hoje.month, hoje.day + n);
  switch (m.namedGroup('rel')) {
    case 'hoje':
      return _iso(hoje);
    case 'amanha':
      return _iso(mais(1));
    case 'depois de amanha':
      return _iso(mais(2));
  }
  if (m.namedGroup('n') case final n?) return _iso(mais(int.parse(n)));
  if (m.namedGroup('sem') case final s?) {
    // "sexta" dita na sexta é a da semana que vem.
    final falta = (_semana[s]! - hoje.weekday + 7) % 7;
    return _iso(mais(falta == 0 ? 7 : falta));
  }
  final dia = int.parse(m.namedGroup('dia') ?? m.namedGroup('d2')!);
  final mesTexto = m.namedGroup('mes') ?? m.namedGroup('m2');
  final ano = int.tryParse(m.namedGroup('a2') ?? '');
  var mes = mesTexto == null ? hoje.month : int.parse(mesTexto);
  var a = ano == null ? hoje.year : (ano < 100 ? 2000 + ano : ano);
  if (ano == null && DateTime.utc(a, mes, dia).isBefore(DateTime.utc(hoje.year, hoje.month, hoje.day))) {
    // Já passou: o próximo mês ("dia 5") ou o próximo ano ("05/01").
    if (mesTexto == null) {
      mes++;
    } else {
      a++;
    }
  }
  final d = DateTime.utc(a, mes, dia);
  return d.day == dia ? _iso(d) : null;
}

/// Lê a frase. [nomes]: equipe e funcionários. [hoje] em aaaa-mm-dd.
/// Null quando sobra só o nome ou a data, sem o que fazer.
TarefaLida? lerTarefa(String frase, Iterable<String> nomes, String hoje) {
  var texto = frase.replaceAll(RegExp(r'\s+'), ' ').trim();
  String? prazo;
  // semAcento troca letra por letra: as posições são as mesmas do texto.
  for (final m in _prazos.allMatches(_norm(texto)).toList().reversed) {
    // "vacinar o lote 3 na quarta" tem uma data só: vale a última que existe.
    final d = _data(m, DateTime.parse(hoje));
    if (d == null) continue;
    prazo = d;
    texto = '${texto.substring(0, m.start)} ${texto.substring(m.end)}'.replaceAll(RegExp(r'\s+'), ' ').trim();
    break;
  }
  String? quem;
  texto = texto.replaceFirst(RegExp(r'^(?:(?:pe[çc]a|pede|pedir|avis[ea]r?|falar?|mandar?|tarefa)\s+(?:para|pra|pro|ao?|com)\s+(?:o\s+|a\s+)?|para\s+(?:o\s+|a\s+)?|pr[oa]\s+)', caseSensitive: false), '');
  final alvo = _norm(texto);
  // O nome inteiro ganha do primeiro nome; dois com o mesmo primeiro nome não dá para saber.
  final cadastro = {for (final n in nomes) if (n.trim().isNotEmpty) n.trim()};
  bool comeca(String n) => alvo == n || alvo.startsWith('$n ') || alvo.startsWith('$n,') || alvo.startsWith('$n:');
  final inteiros = [for (final n in cadastro) if (comeca(_norm(n))) n]..sort((a, b) => b.length.compareTo(a.length));
  final primeiros = [for (final n in cadastro) if (comeca(_norm(n).split(' ').first)) n];
  if (inteiros.isNotEmpty) {
    quem = inteiros.first;
    texto = texto.substring(quem.length);
  } else if (primeiros.length == 1) {
    quem = primeiros.single;
    texto = texto.substring(quem.split(' ').first.length);
  }
  texto = texto.replaceFirst(RegExp(r'^[\s,:;.-]+'), '').replaceFirst(RegExp(r'[\s,:;.-]+$'), '');
  if (quem != null) texto = texto.replaceFirst(RegExp(r'^(?:favor|por favor|para|pra)[\s,]+', caseSensitive: false), '');
  if (texto.isEmpty) return null;
  return TarefaLida('${texto[0].toUpperCase()}${texto.substring(1)}', quem: quem, prazo: prazo);
}

/// A mensagem que vai para quem faz.
String textoDaTarefa(String titulo, {String? quem, String? prazo, String fazenda = ''}) => [
      'Olá${quem == null ? '' : ', ${quem.split(' ').first}'}!${fazenda.isEmpty ? '' : ' Tarefa da $fazenda:'}',
      '*$titulo*',
      if (prazo != null) 'Prazo: ${br(prazo)}',
      'Quando terminar, me avise por aqui.',
    ].join('\n');
