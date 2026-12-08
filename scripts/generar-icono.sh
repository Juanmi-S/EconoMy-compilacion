#!/usr/bin/env bash
# Genera el catálogo con el icono de la app a partir de Recursos/icono-app*.svg.
# Lo usan los flujos de GitHub antes de generar el proyecto: solo funciona en un Mac (sips).
set -euo pipefail

brew install librsvg
carpeta=App/Assets.xcassets/AppIcon.appiconset
mkdir -p "$carpeta"
# Tres variantes (DESIGN.md): la normal, la oscura y la tintada que iOS colorea.
for variante in "" "-oscuro" "-tintado"; do
    rsvg-convert -w 1024 -h 1024 "Recursos/icono-app$variante.svg" -o "$carpeta/AppIcon$variante.png"
    # Sin canal alfa: App Store Connect rechaza iconos con transparencia.
    sips -s format jpeg "$carpeta/AppIcon$variante.png" --out "$carpeta/tmp.jpg" >/dev/null
    sips -s format png "$carpeta/tmp.jpg" --out "$carpeta/AppIcon$variante.png" >/dev/null
    rm "$carpeta/tmp.jpg"
done
printf '{"info":{"author":"xcode","version":1}}\n' > App/Assets.xcassets/Contents.json
cat > "$carpeta/Contents.json" <<'JSON'
{
  "images": [
    {"filename": "AppIcon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"},
    {"appearances": [{"appearance": "luminosity", "value": "dark"}],
     "filename": "AppIcon-oscuro.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"},
    {"appearances": [{"appearance": "luminosity", "value": "tinted"}],
     "filename": "AppIcon-tintado.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}
  ],
  "info": {"author": "xcode", "version": 1}
}
JSON
