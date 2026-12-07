import 'package:flutter_test/flutter_test.dart';
import 'package:eito_gestao_rural/dados/importar_animais.dart';

void main() {
  test('categoria da planilha: sinônimos e sexo errado', () {
    final av = <String>[];
    expect(categoriaDaPlanilha('Matrizes', 'F', null, av), 'Vaca');
    expect(categoriaDaPlanilha('novilho', 'M', null, av), 'Garrote');
    expect(av, isEmpty);
    final cat = categoriaDaPlanilha('Vaca', 'M', null, av);
    expect(cat, isNot('Vaca'));
    expect(av.single, contains('não é de macho'));
    expect(categoriaDaPlanilha('', 'F', null, av), isNull);
  });
}
