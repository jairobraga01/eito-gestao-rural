// Recibo do pagamento de funcionário (diária, salário, vale...): o texto do
// WhatsApp e as linhas do recibo que ele assina no celular.
import '../util/util.dart' show br, moeda;
import 'db.dart';
import 'recibo_venda.dart' show escaparHtml;

const _ate19 = [
  '', 'um', 'dois', 'três', 'quatro', 'cinco', 'seis', 'sete', 'oito', 'nove', 'dez', 'onze', 'doze', 'treze', //
  'quatorze', 'quinze', 'dezesseis', 'dezessete', 'dezoito', 'dezenove',
];
const _dezenas = ['', '', 'vinte', 'trinta', 'quarenta', 'cinquenta', 'sessenta', 'setenta', 'oitenta', 'noventa'];
const _centenas = [
  '', 'cento', 'duzentos', 'trezentos', 'quatrocentos', 'quinhentos', 'seiscentos', 'setecentos', 'oitocentos', 'novecentos', //
];

String _ate999(int n) {
  if (n == 100) return 'cem';
  final r = n % 100;
  return [
    if (n >= 100) _centenas[n ~/ 100],
    if (r > 0) r < 20 ? _ate19[r] : [_dezenas[r ~/ 10], if (r % 10 > 0) _ate19[r % 10]].join(' e '),
  ].join(' e ');
}

String _inteiro(int n) {
  final milhoes = n ~/ 1000000, mil = n ~/ 1000 % 1000, resto = n % 1000;
  final partes = [
    if (milhoes > 0) '${_ate999(milhoes)} ${milhoes == 1 ? 'milhão' : 'milhões'}',
    if (mil > 0) mil == 1 ? 'mil' : '${_ate999(mil)} mil',
  ];
  if (resto == 0) return partes.join(' e ');
  // "mil e duzentos", mas "mil duzentos e cinquenta".
  final comE = resto < 100 || resto % 100 == 0;
  return partes.isEmpty ? _ate999(resto) : '${partes.join(' ')}${comE ? ' e' : ''} ${_ate999(resto)}';
}

/// 1250.5 → "mil duzentos e cinquenta reais e cinquenta centavos".
String valorPorExtenso(num valor) {
  final c = (valor * 100).round(), reais = c ~/ 100, centavos = c % 100;
  return [
    if (reais > 0)
      '${_inteiro(reais)}${reais >= 1000000 && reais % 1000000 == 0 ? ' de' : ''} ${reais == 1 ? 'real' : 'reais'}',
    if (centavos > 0) '${_ate999(centavos)} ${centavos == 1 ? 'centavo' : 'centavos'}',
  ].join(' e ');
}

class ReciboFuncionario {
  /// [p]: item de lancamentosDe (pagamento da ficha ou despesa com o nome dele).
  ReciboFuncionario(Reg f, Reg p, {required this.pagador, this.documentoPagador = '', this.fazenda = ''})
      : nome = '${f['nome'] ?? ''}',
        documento = '${f['documento'] ?? ''}',
        valor = (p['valor'] as num?)?.toDouble() ?? 0,
        data = '${p['data'] ?? ''}',
        referente = [
          switch (p['tipo']) {
            'Adiantamento' => 'vale (adiantamento)',
            'Outro' => 'pagamento',
            final t => '$t'.toLowerCase(),
          },
          if ('${p['obs'] ?? ''}'.trim().isNotEmpty) '${p['obs']}'.trim(),
        ].join(': ');

  final String nome, documento, pagador, documentoPagador, fazenda, data, referente;
  final double valor;

  String get _quemPaga => [
        if (pagador.isEmpty) fazenda.isEmpty ? 'meu contratante' : fazenda else pagador,
        if (documentoPagador.isNotEmpty) 'CPF/CNPJ $documentoPagador',
        if (pagador.isNotEmpty && fazenda.isNotEmpty) fazenda,
      ].join(', ');

  /// O corpo do recibo, na voz de quem recebeu.
  String get declaracao => 'Eu, $nome${documento.isEmpty ? '' : ', CPF $documento'}, recebi de $_quemPaga a quantia de '
      '${moeda(valor)} (${valorPorExtenso(valor)}), referente a $referente.';

  String get textoWhatsApp => [
        '*Recibo de pagamento*',
        declaracao,
        'Data: ${br(data)}',
      ].join('\n\n');

  /// Para imprimir ou salvar em PDF. [assinatura]: PNG em base64.
  String html({String? assinatura}) => '''<!DOCTYPE html><html lang="pt-BR"><head><meta charset="utf-8"><title>Recibo de pagamento</title>
<style>body{font-family:Arial,sans-serif;max-width:720px;margin:24px auto;color:#222;font-size:16px;line-height:1.6}
h1{font-size:22px;color:#2e5d34}.v{float:right;font-size:22px;font-weight:700}.a{margin:72px auto 0;width:320px;text-align:center}
.a img{max-height:90px;max-width:100%;display:block;margin:0 auto -4px}.a div{border-top:1px solid #333;padding-top:6px}</style>
</head><body><span class="v">${moeda(valor)}</span><h1>Recibo de pagamento</h1>
<p>${escaparHtml(declaracao)}</p><p>Data: ${br(data)}</p>
<div class="a">${assinatura == null || assinatura.isEmpty ? '' : '<img src="data:image/png;base64,$assinatura">'}<div>${escaparHtml(nome)}</div></div>
<p style="font-size:11px;color:#888;margin-top:40px">Gerado pelo Eito Gestão Rural</p>
<script>window.onload=function(){window.print()}</script></body></html>''';
}
