/// Fora do navegador não há reconhecimento de voz.
bool get vozDisponivel => false;

Future<(String?, String?)> ouvirFrase() async => (null, 'Reconhecimento de voz indisponível.');

/// Fora do navegador não há voz.
void falarTexto(String texto) {}

/// Fora do navegador não há voz.
bool get falaDisponivel => false;

void falarLinhas(List<String> linhas, {required void Function() aoTerminar}) => aoTerminar();

void pararFala() {}
