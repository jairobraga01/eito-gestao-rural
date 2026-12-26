import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import '../util/planilha.dart';

/// Baixa um arquivo de texto pelo navegador. Retorna false se não der.
bool baixarArquivo(String nome, String conteudo, {String tipo = 'text/plain'}) {
  try {
    final bytes = Uint8List.fromList(utf8.encode(conteudo));
    final opcoes = JSObject()..['type'] = '$tipo;charset=utf-8'.toJS;
    final blob = (globalContext['Blob'] as JSFunction).callAsConstructor<JSObject>([bytes.toJS].toJS, opcoes);
    final url = globalContext['URL'] as JSObject;
    final endereco = url.callMethod<JSString>('createObjectURL'.toJS, blob);
    final doc = globalContext['document'] as JSObject;
    final a = doc.callMethod<JSObject>('createElement'.toJS, 'a'.toJS);
    a['href'] = endereco;
    a['download'] = nome.toJS;
    (doc['body'] as JSObject).callMethod<JSAny?>('appendChild'.toJS, a);
    a.callMethod<JSAny?>('click'.toJS);
    a.callMethod<JSAny?>('remove'.toJS);
    // No Safari do iPhone o download é assíncrono: revogar na hora dá "falha ao baixar".
    Timer(const Duration(minutes: 1), () => url.callMethod<JSAny?>('revokeObjectURL'.toJS, endereco));
    return true;
  } catch (_) {
    return false;
  }
}

/// Abre o "Compartilhar" do celular com o arquivo (lá aparece o Google Drive,
/// o WhatsApp, o e-mail...). Retorna false se o navegador não deixar.
Future<bool> compartilharArquivo(String nome, String conteudo, {String tipo = 'application/json'}) =>
    compartilharBytes(nome, Uint8List.fromList(utf8.encode(conteudo)), tipo);

/// Abre o "Compartilhar" do celular com o arquivo. Retorna false se não der.
Future<bool> compartilharBytes(String nome, Uint8List bytes, String tipo) async {
  try {
    final nav = globalContext['navigator'] as JSObject;
    if (!nav.has('canShare') || !nav.has('share')) return false;
    final opcoes = JSObject()..['type'] = tipo.toJS;
    final arquivo =
        (globalContext['File'] as JSFunction).callAsConstructor<JSObject>([bytes.toJS].toJS, nome.toJS, opcoes);
    final dados = JSObject()
      ..['files'] = [arquivo].toJS
      ..['title'] = nome.toJS;
    final pode = nav.callMethod<JSBoolean>('canShare'.toJS, dados).toDart;
    if (!pode) return false;
    await nav.callMethod<JSPromise<JSAny?>>('share'.toJS, dados).toDart;
    return true;
  } catch (_) {
    return false;
  }
}

/// Baixa um arquivo binário (planilha .xlsx/.ods) pelo navegador. Retorna false se não der.
bool baixarBytes(String nome, Uint8List bytes, String tipo) {
  try {
    final opcoes = JSObject()..['type'] = tipo.toJS;
    final blob = (globalContext['Blob'] as JSFunction).callAsConstructor<JSObject>([bytes.toJS].toJS, opcoes);
    final url = globalContext['URL'] as JSObject;
    final endereco = url.callMethod<JSString>('createObjectURL'.toJS, blob);
    final doc = globalContext['document'] as JSObject;
    final a = doc.callMethod<JSObject>('createElement'.toJS, 'a'.toJS);
    a['href'] = endereco;
    a['download'] = nome.toJS;
    (doc['body'] as JSObject).callMethod<JSAny?>('appendChild'.toJS, a);
    a.callMethod<JSAny?>('click'.toJS);
    a.callMethod<JSAny?>('remove'.toJS);
    Timer(const Duration(minutes: 1), () => url.callMethod<JSAny?>('revokeObjectURL'.toJS, endereco));
    return true;
  } catch (_) {
    return false;
  }
}

/// Abre a janela de escolher arquivo e devolve o texto dele (null se cancelar).
/// Planilha do Excel (.xlsx) ou do LibreOffice (.ods) chega como CSV separado por ";".
/// Lança [FormatException] (com a mensagem para a pessoa) se for .xls antigo.
Future<String?> escolherArquivoTexto({String aceitar = '.json'}) => _escolher(aceitar, (_, __, bytes) {
      final csv = planilhaParaCsv(bytes);
      if (csv != null) return csv;
      // CSV do Excel em português vem em Windows-1252: se não for UTF-8 válido, lê como latin1.
      String t;
      try {
        t = const Utf8Decoder().convert(bytes);
      } on FormatException {
        t = latin1.decode(bytes);
      }
      if (t.startsWith('\uFEFF')) t = t.substring(1);
      return t;
    });

/// Abre a janela de escolher arquivo e devolve nome, tipo e bytes (null se cancelar).
Future<({String nome, String tipo, Uint8List bytes})?> escolherArquivoBytes({String aceitar = '*/*'}) =>
    _escolher(aceitar, (nome, tipo, bytes) => (nome: nome, tipo: tipo, bytes: bytes));

/// Abre um arquivo guardado (PDF, foto) numa aba nova; se o navegador barrar, baixa.
bool abrirArquivo(String nome, Uint8List bytes, String tipo) {
  try {
    final opcoes = JSObject()..['type'] = tipo.toJS;
    final blob = (globalContext['Blob'] as JSFunction).callAsConstructor<JSObject>([bytes.toJS].toJS, opcoes);
    final url = globalContext['URL'] as JSObject;
    final endereco = url.callMethod<JSString>('createObjectURL'.toJS, blob);
    final doc = globalContext['document'] as JSObject;
    final a = doc.callMethod<JSObject>('createElement'.toJS, 'a'.toJS);
    a['href'] = endereco;
    a['target'] = '_blank'.toJS;
    a['rel'] = 'noopener'.toJS;
    (doc['body'] as JSObject).callMethod<JSAny?>('appendChild'.toJS, a);
    a.callMethod<JSAny?>('click'.toJS);
    a.callMethod<JSAny?>('remove'.toJS);
    // A aba nova ainda lê o endereço; libera depois.
    Timer(const Duration(minutes: 2), () => url.callMethod<JSAny?>('revokeObjectURL'.toJS, endereco));
    return true;
  } catch (_) {
    return false;
  }
}

Future<T?> _escolher<T>(String aceitar, T? Function(String nome, String tipo, Uint8List bytes) converter) {
  final c = Completer<T?>();
  try {
    final doc = globalContext['document'] as JSObject;
    final input = doc.callMethod<JSObject>('createElement'.toJS, 'input'.toJS);
    input['type'] = 'file'.toJS;
    input['accept'] = aceitar.toJS;
    // No iPhone e em alguns Android o "change" só chega se o campo estiver na página.
    final estilo = input['style'] as JSObject;
    estilo['position'] = 'fixed'.toJS;
    estilo['left'] = '-9999px'.toJS;
    estilo['opacity'] = '0'.toJS;
    (doc['body'] as JSObject).callMethod<JSAny?>('appendChild'.toJS, input);
    c.future.whenComplete(() {
      try {
        input.callMethod<JSAny?>('remove'.toJS);
      } catch (_) {}
    }).ignore();
    var lendo = false;
    Future<void> ler() async {
      if (lendo || c.isCompleted) return;
      try {
        final files = input['files'] as JSObject?;
        final f = files?.callMethod<JSObject?>('item'.toJS, 0.toJS);
        if (f == null) return;
        lendo = true;
        final buf = await f.callMethod<JSPromise<JSArrayBuffer>>('arrayBuffer'.toJS).toDart;
        final bytes = buf.toDart.asUint8List();
        final nome = (f['name'] as JSString?)?.toDart ?? 'arquivo';
        final tipo = (f['type'] as JSString?)?.toDart ?? '';
        final T? r;
        try {
          r = converter(nome, tipo, bytes);
        } on FormatException catch (e) {
          if (!c.isCompleted) c.completeError(e);
          return;
        }
        if (!c.isCompleted) c.complete(r);
      } catch (_) {
        if (!c.isCompleted) c.complete(null);
      }
    }

    for (final ev in ['change', 'input']) {
      input.callMethod<JSAny?>('addEventListener'.toJS, ev.toJS, ((JSAny _) {
        ler();
      }).toJS);
    }
    input.callMethod<JSAny?>('addEventListener'.toJS, 'cancel'.toJS, ((JSAny _) {
      if (!c.isCompleted) c.complete(null);
    }).toJS);
    // Reserva: quando a tela volta do seletor sem o evento, confere o arquivo escolhido.
    void conferir() {
      for (final ms in [500, 1500, 3000]) {
        Timer(Duration(milliseconds: ms), ler);
      }
    }

    final janela = globalContext['window'] as JSObject;
    janela.callMethod<JSAny?>('addEventListener'.toJS, 'focus'.toJS, ((JSAny _) => conferir()).toJS);
    doc.callMethod<JSAny?>('addEventListener'.toJS, 'visibilitychange'.toJS, ((JSAny _) => conferir()).toJS);
    input.callMethod<JSAny?>('click'.toJS);
  } catch (_) {
    if (!c.isCompleted) c.complete(null);
  }
  return c.future;
}

/// Abre a impressão do navegador com [html] (onde dá para "Salvar como PDF").
bool imprimirHtml(String html) {
  try {
    final doc = globalContext['document'] as JSObject;
    final f = doc.callMethod<JSObject>('createElement'.toJS, 'iframe'.toJS);
    final estilo = f['style'] as JSObject;
    estilo['position'] = 'fixed'.toJS;
    estilo['right'] = '0'.toJS;
    estilo['bottom'] = '0'.toJS;
    estilo['width'] = '0'.toJS;
    estilo['height'] = '0'.toJS;
    estilo['border'] = '0'.toJS;
    f.callMethod<JSAny?>('addEventListener'.toJS, 'load'.toJS, ((JSAny _) {
      final w = f['contentWindow'] as JSObject;
      w.callMethod<JSAny?>('focus'.toJS);
      w.callMethod<JSAny?>('print'.toJS);
      // Tira o quadro um tempo depois (o Safari imprime de forma assíncrona).
      Timer(const Duration(minutes: 1), () => f.callMethod<JSAny?>('remove'.toJS));
    }).toJS);
    f['srcdoc'] = html.toJS;
    (doc['body'] as JSObject).callMethod<JSAny?>('appendChild'.toJS, f);
    return true;
  } catch (_) {
    return false;
  }
}

/// Escolhe o XML, PDF ou foto da nota de compra e devolve o texto lido (null se cancelar).
/// Lança um erro com a mensagem para a pessoa se a leitura falhar.
/// [arquivo] recebe o arquivo escolhido (para guardar junto da venda ou compra).
Future<String?> lerNotaDeArquivo({void Function(String)? aviso,
    void Function(String nome, String tipo, Uint8List bytes)? arquivo}) {
  final c = Completer<String?>();
  try {
    final doc = globalContext['document'] as JSObject;
    final input = doc.callMethod<JSObject>('createElement'.toJS, 'input'.toJS);
    input['type'] = 'file'.toJS;
    input['accept'] = '.xml,.pdf,image/*'.toJS;
    // Como em _escolher: no iPhone o "change" só chega com o campo na página.
    final estilo = input['style'] as JSObject;
    estilo['position'] = 'fixed'.toJS;
    estilo['left'] = '-9999px'.toJS;
    estilo['opacity'] = '0'.toJS;
    (doc['body'] as JSObject).callMethod<JSAny?>('appendChild'.toJS, input);
    c.future.whenComplete(() {
      try {
        input.callMethod<JSAny?>('remove'.toJS);
      } catch (_) {}
    }).ignore();
    var lendo = false;
    Future<void> ler() async {
      if (lendo || c.isCompleted) return;
      try {
        final files = input['files'] as JSObject?;
        final f = files?.callMethod<JSObject?>('item'.toJS, 0.toJS);
        if (f == null) return;
        lendo = true;
        await _entregar(f, 'romaneio', arquivo);
        final r = await _lerNota(f, aviso);
        if (!c.isCompleted) c.complete(r);
      } catch (e) {
        if (!c.isCompleted) c.completeError('Não consegui ler o arquivo. Confira a internet e tente de novo, ou use o XML da nota.');
      }
    }

    input.callMethod<JSAny?>('addEventListener'.toJS, 'change'.toJS, ((JSAny _) {
      ler();
    }).toJS);
    input.callMethod<JSAny?>('addEventListener'.toJS, 'cancel'.toJS, ((JSAny _) {
      if (!c.isCompleted) c.complete(null);
    }).toJS);
    // Reserva: quando a tela volta do seletor sem o evento, confere o arquivo escolhido.
    void conferir() {
      for (final ms in [500, 1500, 3000]) {
        Timer(Duration(milliseconds: ms), ler);
      }
    }

    final janela = globalContext['window'] as JSObject;
    janela.callMethod<JSAny?>('addEventListener'.toJS, 'focus'.toJS, ((JSAny _) => conferir()).toJS);
    doc.callMethod<JSAny?>('addEventListener'.toJS, 'visibilitychange'.toJS, ((JSAny _) => conferir()).toJS);
    input.callMethod<JSAny?>('click'.toJS);
  } catch (_) {
    if (!c.isCompleted) c.complete(null);
  }
  return c.future;
}

/// Entrega os bytes de [f] (File ou Blob) para quem quer guardar o arquivo.
Future<void> _entregar(JSObject f, String nome, void Function(String nome, String tipo, Uint8List bytes)? arquivo) async {
  if (arquivo == null) return;
  try {
    final buf = await f.callMethod<JSPromise<JSArrayBuffer>>('arrayBuffer'.toJS).toDart;
    arquivo((f['name'] as JSString?)?.toDart ?? nome, (f['type'] as JSString?)?.toDart ?? '', buf.toDart.asUint8List());
  } catch (_) {}
}

/// Foto grande da câmera vira um JPEG menor, que ainda dá para ler. Se não der
/// para reduzir, volta a mesma.
Future<Uint8List> reduzirFoto(Uint8List bytes, String tipo) async {
  if (!tipo.startsWith('image/') || bytes.length < 400000) return bytes;
  try {
    final opcoes = JSObject()..['type'] = tipo.toJS;
    final blob = (globalContext['Blob'] as JSFunction).callAsConstructor<JSObject>([bytes.toJS].toJS, opcoes);
    final menor = await globalContext.callMethod<JSPromise<JSArrayBuffer>>('eitoReduzirFoto'.toJS, blob).toDart;
    final r = menor.toDart.asUint8List();
    return r.isEmpty || r.length >= bytes.length ? bytes : r;
  } catch (_) {
    return bytes;
  }
}

/// Lê a foto, o PDF ou o texto que chegou pelo "Compartilhar" do celular
/// (guardado pelo web/sw.js). Null quando não chegou nada.
Future<String?> lerNotaCompartilhada({void Function(String)? aviso,
    void Function(String nome, String tipo, Uint8List bytes)? arquivo}) async {
  final r = await globalContext.callMethod<JSPromise<JSObject?>>('eitoCompartilhado'.toJS).toDart;
  if (r == null) return null;
  final f = r['arquivo'] as JSObject?;
  if (f == null) return (r['texto'] as JSString?)?.toDart;
  aviso?.call('Lendo…');
  await _entregar(f, 'comprovante', arquivo);
  try {
    return await _lerNota(f, aviso);
  } catch (_) {
    throw 'Não consegui ler o arquivo. Confira a internet e compartilhe de novo.';
  }
}

/// Lê o texto de [arquivo] (File ou Blob) no próprio aparelho, avisando o andamento.
Future<String> _lerNota(JSObject arquivo, void Function(String)? aviso) async {
  final progresso = ((JSString status, JSNumber fracao) {
    final pct = (fracao.toDartDouble * 100).round();
    aviso?.call(pct > 0 ? 'Lendo a nota… $pct%' : 'Lendo a nota…');
  }).toJS;
  final r = await globalContext.callMethod<JSPromise<JSString>>('eitoLerNota'.toJS, arquivo, progresso).toDart;
  return r.toDart;
}

/// Lê a foto ou o print que a pessoa copiou (área de transferência) e devolve o texto.
/// Lança um erro com a mensagem para a pessoa se não houver imagem ou a leitura falhar.
Future<String?> lerNotaColada({void Function(String)? aviso,
    void Function(String nome, String tipo, Uint8List bytes)? arquivo}) async {
  final nav = globalContext['navigator'] as JSObject;
  final area = nav['clipboard'] as JSObject?;
  if (area == null || !area.has('read')) {
    throw 'Este navegador não deixa colar imagem. Use o botão "Escolher foto ou PDF".';
  }
  final List<JSObject> itens;
  try {
    // Sem nenhum await antes: o Safari só libera a colagem dentro do toque no botão.
    itens = (await area.callMethod<JSPromise<JSArray<JSObject>>>('read'.toJS).toDart).toDart;
  } catch (_) {
    throw 'Não deu para colar. Toque de novo no botão e confirme em "Colar" quando o celular perguntar.';
  }
  JSObject? imagem;
  for (final item in itens) {
    final tipos = (item['types'] as JSArray<JSString>).toDart.map((t) => t.toDart);
    final tipo = tipos.where((t) => t.startsWith('image/') && t != 'image/svg+xml').firstOrNull;
    if (tipo == null) continue;
    try {
      imagem = await item.callMethod<JSPromise<JSObject>>('getType'.toJS, tipo.toJS).toDart;
      break;
    } catch (_) {}
  }
  if (imagem == null) {
    throw 'Não achei foto copiada. Abra a foto ou o print, toque em Compartilhar e em Copiar, e volte aqui para colar.';
  }
  aviso?.call('Lendo a nota…');
  await _entregar(imagem, 'foto colada', arquivo);
  try {
    return await _lerNota(imagem, aviso);
  } catch (_) {
    throw 'Não consegui ler a imagem colada. Confira a internet e tente de novo.';
  }
}
