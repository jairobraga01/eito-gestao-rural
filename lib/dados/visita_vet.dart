// Visita do veterinário: a data marcada e a lista do que ele tem para fazer
// nela, tirada dos lançamentos (diagnóstico, brucelose, andrológico, IATF).
// A visita fica no diário da fazenda (tipo 'visita_vet').
import 'db.dart';
import 'dia_a_dia.dart' show doDiario;
import 'funcionarios.dart' show pessoasDaFazenda;
import 'gestao.dart' show pendenciasCalendario;
import 'manejo.dart' show TipoFila, filaDoDia;
import 'voz.dart' show semAcento;

String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

/// Visitas marcadas (a mais perto primeiro) ou já feitas (a mais nova primeiro).
List<Reg> visitasVet({required bool feitas}) {
  final l = [for (final r in doDiario('visita_vet')) if ((r['feito'] == true) == feitas) r];
  return feitas ? l : l.reversed.toList();
}

bool _temNome(List<String> l, String nome) => l.any((x) => semAcento(x).trim() == semAcento(nome).trim());

/// Veterinários cadastrados nesta fazenda (Prestadores de Serviço ou
/// Funcionários com a função Veterinário), pelo nome.
List<String> veterinariosCadastrados() {
  final r = <String>[];
  for (final f in pessoasDaFazenda(soAtivos: true)) {
    final nome = _t(f['nome']).trim();
    if (nome.isNotEmpty && semAcento(_t(f['funcao'])).contains('veterinari') && !_temNome(r, nome)) r.add(nome);
  }
  return r;
}

/// Os nomes para escolher na visita: os cadastrados, os da equipe ([daEquipe])
/// e os já usados em outras visitas e protocolos desta fazenda.
List<String> nomesDeVeterinario({List<String> daEquipe = const []}) {
  final r = veterinariosCadastrados();
  for (final n in [
    ...daEquipe,
    for (final v in doDiario('visita_vet')) _t(v['veterinario']),
    for (final p in Db.registros('protocolos'))
      if (p['propriedade_id'] == Db.pid) _t(p['veterinario']),
  ]) {
    if (n.trim().isNotEmpty && !_temNome(r, n)) r.add(n.trim());
  }
  return r;
}

class GrupoVisita {
  GrupoVisita(this.titulo, this.linhas);
  final String titulo;
  final List<String> linhas;
}

/// O que há para o veterinário fazer no dia da visita.
List<GrupoVisita> servicoDaVisita(String data) {
  final diag = <String>[], conf = <String>[], iatf = <String>[], touros = <String>[];
  for (final i in filaDoDia(data)) {
    if (i.tipo == TipoFila.protocolo && !i.titulo.startsWith('Amanhã')) {
      iatf.add('${i.titulo} · ${i.detalhe}');
    } else if (i.chave.startsWith('androl_')) {
      touros.add(i.detalhe);
    } else if (i.tipo == TipoFila.diagnostico) {
      final brinco = _t(Db.registro('animais', i.animalId)?['brinco']);
      (i.chave.startsWith('conf_') ? conf : diag).add('Brinco $brinco · ${i.detalhe}');
    }
  }
  // Só o veterinário (ou o vacinador dele) aplica a B19.
  final brucelose = [for (final (item, brincos) in pendenciasCalendario(data)) if (item.id == 'brucelose') ...brincos.map((b) => 'Brinco $b')];
  return [
    for (final (t, l) in [
      ('IATF do dia', iatf),
      ('Diagnóstico de gestação', diag),
      ('Confirmar prenhez', conf),
      ('Vacina de brucelose', brucelose),
      ('Exame andrológico', touros),
    ])
      if (l.isNotEmpty) GrupoVisita(t, l),
  ];
}

/// A lista da visita para mandar ao veterinário pelo WhatsApp.
String textoVisitaVet(Reg v) {
  final d = _dia(v['data']);
  final pedido = _t(v['pedido']).trim();
  return [
    '*Visita do veterinário · ${_t(Db.prop.value?['nome'])}*',
    'Data: ${d.length == 10 ? '${d.substring(8)}/${d.substring(5, 7)}/${d.substring(0, 4)}' : '-'}'
        '${_t(v['hora']).isEmpty ? '' : ' às ${v['hora']}'}',
    for (final g in servicoDaVisita(d)) ...['', '*${g.titulo} (${g.linhas.length})*', ...g.linhas],
    if (pedido.isNotEmpty) ...['', '*Também*', pedido],
  ].join('\n');
}
