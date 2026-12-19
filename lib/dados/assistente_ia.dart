// "Pergunte ao Eito" com IA: quando o app não reconhece a pergunta, ela vai
// para o Gemini (Firebase AI Logic) junto com um resumo da fazenda montado
// aqui, com as mesmas contas que o app já faz. Só vai o resumo, nunca o banco
// inteiro; quem é da equipe de campo não manda dados do financeiro.
import 'package:firebase_ai/firebase_ai.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'analises_ia.dart' show proximasEtapas;
import 'assistente.dart';
import 'db.dart';
import 'servicos_nuvem.dart';

String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);
String _br(String iso) => iso.length < 10 ? iso : '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}';

/// Perguntas que o app já responde e que entram no resumo mandado à IA.
const _perguntasDoResumo = [
  'Quantos animais eu tenho?',
  'Quantas vacas prenhes?',
  'Quantas vacas estão vazias?',
  'Partos dos próximos 60 dias',
  'Animais em carência',
  'Peso médio do rebanho',
  'Pior GMD do rebanho',
  'Animais sem pesar há 90 dias',
  'Quantos nascimentos este ano?',
  'Quantas mortes este ano?',
  'Quanto choveu este ano?',
];
const _perguntasFinanceiras = [
  'Quanto gastei este mês?',
  'Quanto gastei este ano?',
  'Quanto vendi este ano?',
  'Parcelas que vencem nos próximos 90 dias',
  'Quanto vale o rebanho?',
];

/// Resumo da propriedade aberta, em texto, para a IA responder com base nele.
String contextoParaIa(String hoje, {int maxDetalhes = 12}) {
  final b = StringBuffer();
  final f = Db.registro('propriedades', Db.pid);
  b.writeln('Fazenda: ${_t(f?['nome']).isEmpty ? 'sem nome' : f!['nome']}${_t(f?['cidade']).isEmpty ? '' : ' (${f!['cidade']})'}');
  b.writeln('Hoje: ${_br(hoje)}');
  final perguntas = [..._perguntasDoResumo, if (!Db.ehCampo) ..._perguntasFinanceiras];
  for (final q in perguntas) {
    final r = responder(q, hoje);
    if (!r.entendeu) continue;
    b.writeln();
    b.writeln('## $q');
    b.writeln(r.texto);
    for (final d in r.detalhes.take(maxDetalhes)) {
      b.writeln('- $d');
    }
    if (r.detalhes.length > maxDetalhes) b.writeln('- (+${r.detalhes.length - maxDetalhes})');
  }

  final etapas = proximasEtapas(hoje, dias: 30);
  b.writeln();
  b.writeln('## Fases da IATF nos próximos 30 dias');
  if (etapas.isEmpty) b.writeln('Nenhuma.');
  for (final e in etapas.take(maxDetalhes)) {
    b.writeln('- ${_br(e.data)}: ${e.etapa} · ${_t(e.protocolo['nome'])} · ${e.vacas.length} vacas');
  }

  // Vacinas e remédios com a próxima aplicação nos próximos 30 dias.
  final ate = Db.dataEtapa(hoje, 30);
  final aplic = <String, int>{};
  for (final s in Db.registros('sanidade')) {
    final p = _dia(s['proxima']);
    final a = Db.registro('animais', s['animal_id']);
    if (p.length != 10 || p.compareTo(hoje) < 0 || p.compareTo(ate) > 0 || a == null) continue;
    if (int.tryParse('${a['propriedade_id']}') != Db.pid || (a['status'] ?? 'Ativo') != 'Ativo') continue;
    final k = '${_br(p)}: ${_t(s['produto']).isEmpty ? 'Aplicação' : s['produto']}';
    aplic[k] = (aplic[k] ?? 0) + 1;
  }
  b.writeln();
  b.writeln('## Vacinas e remédios nos próximos 30 dias');
  if (aplic.isEmpty) b.writeln('Nenhum marcado.');
  for (final e in aplic.entries.take(maxDetalhes)) {
    b.writeln('- ${e.key} (${e.value} animais)');
  }
  return b.toString();
}

const _instrucoes = '''
Você é o assistente do Eito, um app de gestão de gado de corte usado por produtores rurais do Brasil.
Responda em português do Brasil, simples e curto (no máximo 6 linhas), como quem conversa no curral.
Use só os números do RESUMO DA FAZENDA; não invente dados. Se o resumo não tiver a informação, diga
isso e indique onde lançar ou consultar no app. Pode dar orientação técnica geral de pecuária
(manejo, sanidade, reprodução, nutrição), deixando claro que é orientação geral e que o veterinário
ou zootecnista da fazenda deve confirmar. Não fale de assuntos fora da fazenda.''';

/// Pergunta à IA. [historico]: perguntas e respostas anteriores da conversa.
/// Devolve a resposta ou lança uma mensagem amigável (String).
Future<Resposta> perguntarIa(String pergunta, String hoje, {List<(String, String)> historico = const []}) async {
  if (!iaDisponivel) throw 'A IA ainda não foi ligada no Eito.';
  final prefs = await SharedPreferences.getInstance();
  final usadas = prefs.getString('ia_dia') == hoje ? prefs.getInt('ia_qtd') ?? 0 : 0;
  if (usadas >= limiteIaPorDia) {
    throw 'Chegou ao limite de $limiteIaPorDia perguntas à IA por hoje neste aparelho. Amanhã libera de novo.';
  }
  final modelo = FirebaseAI.googleAI().generativeModel(
    model: modeloIa,
    systemInstruction: Content.system(_instrucoes),
    generationConfig: GenerationConfig(maxOutputTokens: 500, temperature: 0.3),
  );
  final conversa = StringBuffer()
    ..writeln('RESUMO DA FAZENDA')
    ..writeln(contextoParaIa(hoje));
  for (final (q, r) in historico.reversed.take(3).toList().reversed) {
    conversa
      ..writeln('Pergunta anterior: $q')
      ..writeln('Resposta anterior: $r');
  }
  conversa.writeln('PERGUNTA: $pergunta');
  try {
    final r = await modelo.generateContent([Content.text(conversa.toString())]).timeout(const Duration(seconds: 40));
    await prefs.setString('ia_dia', hoje);
    await prefs.setInt('ia_qtd', usadas + 1);
    final texto = (r.text ?? '').trim();
    if (texto.isEmpty) throw 'vazia';
    return Resposta(texto, daIa: true);
  } catch (e) {
    if (e is String && e != 'vazia') rethrow;
    throw 'A IA não respondeu agora. Confira a internet e tente de novo.';
  }
}
