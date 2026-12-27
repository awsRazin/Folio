#!/bin/sh
# Run this from Folio-Debian after npm run build.
set -eu
umask 022
test -s dist/index.html
test -s dist/app.js
test -s dist/pdf.worker.js
root=$(mktemp -d)
trap 'rm -rf -- "$root"' EXIT
appid=io.github.awsRazin.Folio
app="$root/usr/share/folio"
doc="$root/usr/share/doc/folio-notes"
mkdir -p "$root/DEBIAN" "$app/editor" "$doc" "$root/usr/bin" out
install -Dm644 linux/control "$root/DEBIAN/control"
install -Dm644 linux/folio.py "$app/folio.py"
printf '%s\n' '#!/bin/sh' 'exec /usr/bin/python3 -I -B /usr/share/folio/folio.py "$@"' > "$root/usr/bin/folio"
chmod 755 "$root/usr/bin/folio"
install -Dm644 "linux/$appid.desktop" "$root/usr/share/applications/$appid.desktop"
desktop-file-validate "$root/usr/share/applications/$appid.desktop"
install -Dm644 public/art/folio512.png "$root/usr/share/icons/hicolor/512x512/apps/$appid.png"
cp -R dist/. "$app/editor/"
mv "$app/editor/licenses.txt" "$doc/copyright"
install -m644 README.md "$doc/README.md"
find "$root" -type d -exec chmod 755 {} +
find "$root/usr/share" -type f -exec chmod 644 {} +
(cd "$root" && find usr -type f -print0 | LC_ALL=C sort -z | xargs -0 md5sum > DEBIAN/md5sums)
printf 'Installed-Size: %s\n' "$(du -ks "$root/usr" | cut -f1)" >> "$root/DEBIAN/control"
dpkg-deb --root-owner-group -Zxz --build "$root" out/Folio-Debian.deb
(cd out && sha256sum Folio-Debian.deb > Folio-Debian.deb.sha256 && sha256sum --check Folio-Debian.deb.sha256)
dpkg-deb --info out/Folio-Debian.deb
