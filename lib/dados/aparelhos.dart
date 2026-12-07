/// Guia geral de bastões e balanças por marca: qual conexão tentar primeiro e
/// as dicas de cada uma. Não depende de aparelho homologado: o Eito entende
/// qualquer bastão que mande o brinco de 15 dígitos e qualquer balança que
/// mande o peso em texto (ver leitura_serial.dart).
library;

/// Jeitos de ligar o aparelho ao Eito.
enum Conexao { direta, serial, teclado }

extension ConexaoTexto on Conexao {
  String get nome => switch (this) {
        Conexao.direta => 'Conexão direta (Bluetooth BLE)',
        Conexao.serial => 'Porta serial (Bluetooth clássico ou cabo)',
        Conexao.teclado => 'Modo teclado',
      };
}

class Aparelho {
  final String id;
  final String marca;
  final String exemplos;

  /// 'bastao', 'balanca' ou 'ambos'.
  final String tipo;

  /// Ordem recomendada fora do iPhone.
  final List<Conexao> conexoes;
  final List<String> dicas;

  const Aparelho({
    required this.id,
    required this.marca,
    required this.exemplos,
    required this.tipo,
    required this.conexoes,
    required this.dicas,
  });
}

const dicaManual = 'Os nomes dos menus mudam de modelo para modelo: confira no manual do aparelho.';

const aparelhos = <Aparelho>[
  Aparelho(
    id: 'allflex',
    marca: 'Allflex / MSD / Agrident',
    exemplos: 'Bastões RS420, RS320, AWR250, AWR300',
    tipo: 'bastao',
    conexoes: [Conexao.serial, Conexao.teclado, Conexao.direta],
    dicas: [
      'Pareie o bastão nos Ajustes › Bluetooth do celular ou do computador. A senha costuma ser 1234.',
      'Deixe o número do brinco com 15 dígitos (no programa de configuração do bastão).',
      'No iPhone, use o modo "teclado virtual" do bastão.',
    ],
  ),
  Aparelho(
    id: 'datamars',
    marca: 'Datamars / Tru-Test',
    exemplos: 'Bastões XRS2i, SRS2i; indicadores S3, ID5000, XR5000, EziWeigh',
    tipo: 'ambos',
    conexoes: [Conexao.direta, Conexao.serial, Conexao.teclado],
    dicas: [
      'Ligue o Bluetooth no menu do indicador ou do bastão.',
      'Se não aparecer na Conexão direta, pareie nos Ajustes › Bluetooth e use a Porta serial.',
      'Indicador que lê bastão e peso juntos: o Eito separa o brinco e o peso da mesma linha.',
    ],
  ),
  Aparelho(
    id: 'gallagher',
    marca: 'Gallagher',
    exemplos: 'Bastões HR4, HR5; indicadores TW e TWR',
    tipo: 'ambos',
    conexoes: [Conexao.direta, Conexao.serial, Conexao.teclado],
    dicas: [
      'Ligue o Bluetooth no menu do aparelho.',
      'Se não aparecer na Conexão direta, pareie nos Ajustes › Bluetooth e use a Porta serial.',
    ],
  ),
  Aparelho(
    id: 'nacional',
    marca: 'Indicadores nacionais',
    exemplos: 'Coimma, Beckhauser, Balmak, Toledo, Açores, Valfran e outros',
    tipo: 'balanca',
    conexoes: [Conexao.serial, Conexao.teclado, Conexao.direta],
    dicas: [
      'Deixe a saída serial do indicador no modo "contínuo" (manda o peso o tempo todo).',
      'Com Bluetooth: pareie nos Ajustes › Bluetooth e use a Porta serial.',
      'Sem Bluetooth: no computador, ligue a saída RS-232 com um cabo adaptador USB-serial; '
          'no celular, use um adaptador Bluetooth-serial RS-232 (vendido pronto).',
      'A velocidade (baud) tem de ser a mesma do indicador. A mais comum é 9600.',
    ],
  ),
  Aparelho(
    id: 'generico',
    marca: 'Importados e genéricos',
    exemplos: 'Bastões de brinco e balanças com Bluetooth de outras marcas',
    tipo: 'ambos',
    conexoes: [Conexao.direta, Conexao.serial, Conexao.teclado],
    dicas: [
      'Tente a Conexão direta; muitos usam Bluetooth BLE.',
      'Se não aparecer, pareie nos Ajustes › Bluetooth e use a Porta serial.',
    ],
  ),
  Aparelho(
    id: 'outro',
    marca: 'Outra marca / não sei',
    exemplos: 'Tente as conexões nesta ordem',
    tipo: 'ambos',
    conexoes: [Conexao.direta, Conexao.serial, Conexao.teclado],
    dicas: [
      'Faça uma leitura em cada tipo de conexão até aparecer no Teste de leitura.',
      'Se nenhuma funcionar, toque em "Enviar teste ao suporte" com o aparelho ligado.',
    ],
  ),
];

Aparelho? aparelhoPorId(String? id) {
  for (final a in aparelhos) {
    if (a.id == id) return a;
  }
  return null;
}

/// Conexões na ordem a tentar. No iPhone o Safari não tem Bluetooth nem porta
/// serial: só o modo teclado funciona.
List<Conexao> ordemDeConexoes(Aparelho? a, {required bool iphone}) {
  if (iphone) return const [Conexao.teclado];
  return a?.conexoes ?? const [Conexao.direta, Conexao.serial, Conexao.teclado];
}

/// Texto para mandar ao suporte quando o aparelho não funciona.
String textoTesteSuporte({
  Aparelho? aparelho,
  String? conexao,
  required String plataforma,
  required List<String> linhasCruas,
  required List<String> leituras,
}) {
  final b = StringBuffer('Teste de bastão/balança no Eito\n');
  b.writeln('Aparelho: ${aparelho == null ? 'não escolhido' : '${aparelho.marca} (${aparelho.exemplos})'}');
  b.writeln('Conexão: ${conexao ?? 'nenhuma conectada'}');
  b.writeln('Aparelho do usuário: $plataforma');
  b.writeln('Leituras entendidas pelo Eito: ${leituras.isEmpty ? 'nenhuma' : leituras.take(10).join(' | ')}');
  b.writeln('O que o aparelho mandou (mais novo primeiro):');
  if (linhasCruas.isEmpty) {
    b.writeln('(nada chegou pela conexão direta ou serial)');
  } else {
    for (final l in linhasCruas.take(20)) {
      b.writeln(l.replaceAll(RegExp(r'[\x00-\x1F]'), '·'));
    }
  }
  return b.toString().trimRight();
}
