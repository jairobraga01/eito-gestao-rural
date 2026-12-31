"""Põe no sw.js a lista dos arquivos do app, com a impressão digital (SHA-256)
e o tamanho de cada um. Com ela o celular baixa só o que mudou na versão nova.

Uso: python3 scripts/lista_do_app.py build/web 237
"""
import hashlib
import json
import re
import sys
from pathlib import Path

FORA = re.compile(
    r'(^sw\.js$|\.map$|\.symbols$|^\.last_build_id$|^flutter_service_worker\.js$|^robots\.txt$|^sitemap\.xml$|^version\.json$'
    # Divulgação e vídeo só abrem com sinal; os outros desenhistas do Flutter não são usados.
    r'|^\.well-known/|^marketing/|^video/|^capa-link\.jpg$|skwasm|^canvaskit/(webparagraph|wimp)|\.html$)'
)


def lista(pasta: Path) -> dict:
    r = {}
    for p in sorted(pasta.rglob('*')):
        nome = p.relative_to(pasta).as_posix()
        if p.is_file() and (nome == 'index.html' or not FORA.search(nome)):
            dados = p.read_bytes()
            r[nome] = [hashlib.sha256(dados).hexdigest()[:32], len(dados)]
    return r


def main() -> None:
    pasta, versao = Path(sys.argv[1]), int(sys.argv[2])
    arquivos = lista(pasta)
    for n in ('index.html', 'main.dart.js', 'flutter_bootstrap.js', 'canvaskit/canvaskit.wasm', 'canvaskit/chromium/canvaskit.wasm'):
        if n not in arquivos:
            sys.exit(f'Falta {n} no app compilado')
    sw = (pasta / 'sw.js').read_text(encoding='utf-8')
    sw, a = re.subn(r"const CACHE = 'eito-v\d+';", f"const CACHE = 'eito-v{versao}';", sw)
    sw, b = re.subn(r'\{/\* ARQUIVOS_DO_APP \*/\}', lambda _: json.dumps(arquivos, ensure_ascii=False, separators=(',', ':')), sw)
    if a != 1 or b != 1:
        sys.exit('sw.js sem o lugar da versão ou da lista')
    (pasta / 'sw.js').write_text(sw, encoding='utf-8')
    print(f'Versão {versao}: {len(arquivos)} arquivos, {sum(t for _, t in arquivos.values()) / 1e6:.1f} MB')


if __name__ == '__main__':
    main()
