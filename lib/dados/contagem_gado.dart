// Contagem de cabeças: contador da porteira, contagem por toque na foto e
// (nas etapas seguintes) contagem automática em foto e vídeo. O resultado vai
// para a tabela `contagens`, comparado com o saldo do piquete.

/// Como a contagem foi feita (gravado no campo `metodo` da contagem).
const metodoDigitado = 'Digitado',
    metodoPorteira = 'Contador da porteira',
    metodoFoto = 'Toque na foto',
    metodoFotoAuto = 'Foto automática',
    metodoVideo = 'Vídeo da porteira';

const _palavras = {
  'um': 1, 'uma': 1, 'dois': 2, 'duas': 2, 'tres': 3, 'três': 3, 'quatro': 4, 'cinco': 5, 'seis': 6,
  'sete': 7, 'oito': 8, 'nove': 9, 'dez': 10, 'onze': 11, 'doze': 12, 'treze': 13, 'quatorze': 14,
  'catorze': 14, 'quinze': 15, 'dezesseis': 16, 'dezessete': 17, 'dezoito': 18, 'dezenove': 19, 'vinte': 20,
  'trinta': 30, 'quarenta': 40, 'cinquenta': 50,
};

/// Quanto somar ao contador pelo que a pessoa falou: "mais cinco" = 5, "3" = 3,
/// "menos dois" = -2, "passou um" = 1, "vinte e três" = 23. Devolve null se não entendeu.
int? passoDaFala(String frase) {
  final t = frase.toLowerCase().trim();
  if (t.isEmpty) return null;
  final negativo = RegExp(r'\b(menos|tira|tirar|volta|voltou|errei)\b').hasMatch(t);
  int? n;
  final digitos = RegExp(r'\d+').firstMatch(t);
  if (digitos != null) {
    n = int.tryParse(digitos[0]!);
  } else {
    var soma = 0;
    for (final p in t.split(RegExp(r'[^a-zà-ú]+'))) {
      soma += _palavras[p] ?? 0;
    }
    if (soma > 0) n = soma;
    // "mais um" já veio como 1; "passou" ou "mais" sozinho conta um.
    if (n == null && RegExp(r'\b(mais|passou|conta|boi|vaca)\b').hasMatch(t)) n = 1;
  }
  if (n == null || n == 0 || n > 500) return null;
  return negativo ? -n : n;
}

/// Ponto marcado numa foto, em fração da largura/altura (0 a 1).
/// [auto] = marcado pela contagem automática (a pessoa confere).
class Marca {
  const Marca(this.x, this.y, {this.auto = false});
  final double x, y;
  final bool auto;
}

/// Índice da marca perto do toque (distância em fração da largura), ou -1.
int marcaPerto(List<Marca> marcas, double x, double y, double raio, double proporcao) {
  var melhor = -1;
  var menor = raio * raio;
  for (var i = 0; i < marcas.length; i++) {
    final dx = marcas[i].x - x, dy = (marcas[i].y - y) / proporcao;
    final d = dx * dx + dy * dy;
    if (d <= menor) {
      menor = d;
      melhor = i;
    }
  }
  return melhor;
}

/// Texto curto do resultado contra o saldo do piquete.
String comparacaoSaldo(int contado, int? esperado) {
  if (esperado == null) return 'Contou $contado.';
  final d = contado - esperado;
  if (d == 0) return 'Bateu com o saldo do piquete ($esperado).';
  return d < 0 ? 'Faltam ${-d} para o saldo do piquete ($esperado).' : 'Passou $d do saldo do piquete ($esperado).';
}

// ---------- Vídeo da porteira ----------

/// Um animal que atravessou a linha da porteira no vídeo.
/// [sentido] 1 = entrou (para o lado da seta), -1 = voltou.
class Passagem {
  const Passagem(this.segundo, this.sentido, this.foto);
  final double segundo;
  final int sentido;
  final List<int>? foto; // JPEG pequeno do animal na passagem
}

/// Total do vídeo depois da conferência: entradas menos voltas, sem as
/// passagens que a pessoa tirou (índices em [tiradas]), mais o ajuste à mão.
int saldoVideo(List<Passagem> passagens, Set<int> tiradas, int ajuste) {
  var n = ajuste;
  for (var i = 0; i < passagens.length; i++) {
    if (!tiradas.contains(i)) n += passagens[i].sentido;
  }
  return n < 0 ? 0 : n;
}

/// "1:05" a partir de segundos.
String minutoSegundo(double s) {
  final t = s.floor();
  return '${t ~/ 60}:${(t % 60).toString().padLeft(2, '0')}';
}
