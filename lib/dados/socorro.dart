// Socorro na fazenda: telefones, hospital mais perto e onde fica a sede.
// config 'socorro_{fazenda}': {hospital, hospital_tel, vizinho, vizinho_tel, chegar}
import 'clima.dart' show localDaFazenda;
import 'db.dart';

String _t(Object? v) => v == null ? '' : '$v';

/// Telefones públicos. O do Disque-Intoxicação é o da Anvisa (conferido em 29/12/2026).
const telefonesSocorro = <(String, String, String)>[
  ('SAMU', '192', 'Acidente, infarto, desmaio, parto'),
  ('Bombeiros', '193', 'Fogo, resgate, afogamento'),
  ('Polícia Militar', '190', 'Roubo, ameaça'),
  ('Disque-Intoxicação', '08007226001', 'Veneno, picada de cobra, escorpião'),
];

/// Primeiros passos na picada de cobra (Ministério da Saúde e Saúde do Paraná, lidos em 29/12/2026).
const picadaDeCobra = [
  'Lave o lugar com água e sabão.',
  'Tire anel, relógio, bota e roupa apertada: vai inchar.',
  'Deixe a pessoa quieta, com o braço ou a perna levantada.',
  'Leve logo ao hospital. O soro só é dado lá.',
  'NÃO amarre, NÃO corte, NÃO chupe e NÃO ponha nada na picada.',
  'NÃO dê pinga nem querosene.',
];

Reg dadosSocorro() => Db.registro('config', 'socorro_${Db.pid}') ?? const {};
Future<void> salvarSocorro(Reg v) => Db.salvarConfig('socorro_${Db.pid}', v);

/// "-15,31000, -49,12000", para falar no telefone.
String? coordenadasSede() {
  final p = localDaFazenda(Db.pid);
  return p == null ? null : '${p.lat.toStringAsFixed(5)}, ${p.lng.toStringAsFixed(5)}';
}

String textoSocorro() {
  final f = Db.registro('propriedades', Db.pid), d = dadosSocorro(), c = coordenadasSede();
  return [
    '*PRECISO DE SOCORRO*',
    'Fazenda ${_t(f?['nome'])}${_t(f?['uf']).isEmpty ? '' : ', ${f!['uf']}'}',
    if (c != null) 'Localização: https://www.google.com/maps?q=${c.replaceAll(' ', '')}',
    if (_t(d['chegar']).isNotEmpty) 'Como chegar: ${d['chegar']}',
  ].join('\n');
}
