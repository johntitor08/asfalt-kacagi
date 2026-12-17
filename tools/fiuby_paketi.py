"""Web derlemesinden fiuby.com için zip hazırlar.

Kullanım: python tools/fiuby_paketi.py build/web cikti.zip

fiuby büyük dosyaların brotli kopyasını (index.pck.br) sunuyor ama .pck kopyasına
"Content-Encoding: br" başlığını koymuyor; motor sıkıştırılmış veriyi alıp siyah ekranda
kalıyor. Range başlıklı istekler asıl dosyaya gittiği için .pck bu başlıkla istenir.
"""
import os
import sys
import zipfile

YAMA = """<script>
(function () {
	const asil = window.fetch;
	window.fetch = function (url, secenek) {
		if (typeof url === 'string' && url.endsWith('.pck')) {
			return asil.call(window, url, Object.assign({}, secenek, { headers: { Range: 'bytes=0-' } }));
		}
		return asil.apply(window, arguments);
	};
})();
</script>
"""

kaynak, cikti = sys.argv[1], sys.argv[2]
with open(os.path.join(kaynak, "index.html"), encoding="utf-8") as f:
    html = f.read()
isaret = '<script src="index.js"></script>'
assert html.count(isaret) == 1, "index.html beklenen yapıda değil"
html = html.replace(isaret, YAMA + isaret)
with zipfile.ZipFile(cikti, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
    for ad in sorted(os.listdir(kaynak)):
        if ad.endswith(".import"):
            continue
        if ad == "index.html":
            z.writestr(ad, html)
        else:
            z.write(os.path.join(kaynak, ad), ad)
print("ok", os.path.getsize(cikti))
