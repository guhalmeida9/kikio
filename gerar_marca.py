# Gera os ícones e o manifest do Kikio na pasta web/ (roda no fluxo de publicação).
import json
import os

from PIL import Image, ImageDraw, ImageFilter

BG = (9, 9, 15, 255)
PURPLE = (155, 109, 255, 255)
WHITE = (255, 255, 255, 255)


def desenhar(tam, maskable=False):
    s = tam * 4  # desenha grande e reduz, para as bordas ficarem suaves
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if maskable:
        d.rectangle([0, 0, s, s], fill=BG)
    else:
        d.rounded_rectangle([0, 0, s - 1, s - 1], radius=int(s * 0.22), fill=BG)

    cx = cy = s / 2
    R = s * (0.30 if maskable else 0.36)

    # brilho roxo suave atrás do anel
    brilho = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    ImageDraw.Draw(brilho).ellipse(
        [cx - R * 1.12, cy - R * 1.12, cx + R * 1.12, cy + R * 1.12],
        fill=(155, 109, 255, 90),
    )
    brilho = brilho.filter(ImageFilter.GaussianBlur(s * 0.05))
    img = Image.alpha_composite(img, brilho)
    d = ImageDraw.Draw(img)

    # anel roxo
    d.ellipse([cx - R, cy - R, cx + R, cy + R], outline=PURPLE, width=int(s * 0.045))

    # letra K desenhada com linhas (não depende de fonte)
    w = int(s * 0.075)
    H = R * 0.52
    hx = cx - R * 0.30

    def traco(p, q):
        d.line([p, q], fill=WHITE, width=w)
        for x, y in (p, q):
            d.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=WHITE)

    traco((hx, cy - H), (hx, cy + H))                                  # haste
    traco((hx, cy + H * 0.08), (cx + R * 0.40, cy - H))                # braço de cima
    traco((hx + R * 0.16, cy - H * 0.12), (cx + R * 0.42, cy + H))     # braço de baixo

    return img.resize((tam, tam), Image.LANCZOS)


def main():
    os.makedirs("web/icons", exist_ok=True)
    desenhar(192).save("web/icons/Icon-192.png")
    desenhar(512).save("web/icons/Icon-512.png")
    desenhar(192, True).save("web/icons/Icon-maskable-192.png")
    desenhar(512, True).save("web/icons/Icon-maskable-512.png")
    desenhar(64).save("web/favicon.png")

    manifest = {
        "name": "Kikio",
        "short_name": "Kikio",
        "description": "O futebol em todos os detalhes.",
        "start_url": ".",
        "display": "standalone",
        "background_color": "#09090F",
        "theme_color": "#09090F",
        "orientation": "portrait-primary",
        "prefer_related_applications": False,
        "icons": [
            {"src": "icons/Icon-192.png", "sizes": "192x192", "type": "image/png"},
            {"src": "icons/Icon-512.png", "sizes": "512x512", "type": "image/png"},
            {"src": "icons/Icon-maskable-192.png", "sizes": "192x192",
             "type": "image/png", "purpose": "maskable"},
            {"src": "icons/Icon-maskable-512.png", "sizes": "512x512",
             "type": "image/png", "purpose": "maskable"},
        ],
    }
    with open("web/manifest.json", "w", encoding="utf-8") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)
    print("marca gerada")


main()
