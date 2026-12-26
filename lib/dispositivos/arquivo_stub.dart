import 'dart:typed_data';

/// Fora do navegador não há download de arquivo.
bool baixarArquivo(String nome, String conteudo, {String tipo = 'text/plain'}) => false;

/// Fora do navegador não há escolha de arquivo.
Future<String?> escolherArquivoTexto({String aceitar = '.json'}) async => null;

/// Fora do navegador não há escolha de arquivo.
Future<({String nome, String tipo, Uint8List bytes})?> escolherArquivoBytes({String aceitar = '*/*'}) async => null;

/// Fora do navegador não há como abrir o arquivo.
bool abrirArquivo(String nome, Uint8List bytes, String tipo) => false;

/// Fora do navegador não há impressão.
bool imprimirHtml(String html) => false;

/// Fora do navegador não há leitura de nota.
Future<String?> lerNotaDeArquivo({void Function(String)? aviso,
        void Function(String nome, String tipo, Uint8List bytes)? arquivo}) async =>
    null;

/// Fora do navegador não há como colar imagem.
Future<String?> lerNotaColada({void Function(String)? aviso,
        void Function(String nome, String tipo, Uint8List bytes)? arquivo}) async =>
    null;

/// Fora do navegador nada chega pelo "Compartilhar".
Future<String?> lerNotaCompartilhada({void Function(String)? aviso,
        void Function(String nome, String tipo, Uint8List bytes)? arquivo}) async =>
    null;

/// Fora do navegador a foto fica como está.
Future<Uint8List> reduzirFoto(Uint8List bytes, String tipo) async => bytes;

/// Fora do navegador não há o "Compartilhar" do celular.
Future<bool> compartilharBytes(String nome, Uint8List bytes, String tipo) async => false;

bool baixarBytes(String nome, Uint8List bytes, String tipo) => false;

/// Fora do navegador não há o "Compartilhar" do celular.
Future<bool> compartilharArquivo(String nome, String conteudo, {String tipo = 'application/json'}) async => false;
