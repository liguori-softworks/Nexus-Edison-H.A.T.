# Ingrandisce 2x gli artwork originali di tutte le carte (da 624 a 1248 pixel) restando fedele al disegno:
# il modello Real-ESRGAN (realesr-general-x4v3, licenza BSD-3) ripulisce le linee, poi ogni immagine viene corretta
# sull'originale, così colori, ombre e forme restano gli stessi. Lo lancia da solo il file apk.yml.
# Uso: python migliora-artwork.py <cartella carte> [minuti massimi]
import os, sys, time, glob
import cv2, numpy as np, onnxruntime as ort

QUI = os.path.dirname(os.path.abspath(__file__))
CARTE = sys.argv[1]; LIMITE = float(sys.argv[2]) * 60 if len(sys.argv) > 2 else 1e9
MODELLO = next(p for p in (os.path.join(QUI, 'ingrandisci.onnx'), 'ingrandisci.onnx') if os.path.exists(p))
opz = ort.SessionOptions(); opz.intra_op_num_threads = os.cpu_count() or 2
rete = ort.InferenceSession(MODELLO, opz, providers=['CPUExecutionProvider'])

def ingrandisci(img, lato=1248, blocco=312, bordo=16):
    h, w = img.shape[:2]; q = cv2.copyMakeBorder(img, bordo, bordo, bordo, bordo, cv2.BORDER_REFLECT_101); out = np.zeros((h * 4, w * 4, 3), 'f4')
    for y in range(0, h, blocco):
        for x in range(0, w, blocco):
            hh, ww = min(blocco, h - y), min(blocco, w - x); t = q[y:y + hh + 2 * bordo, x:x + ww + 2 * bordo]
            r = rete.run(None, {'x': (t[..., ::-1].astype('f4') / 255).transpose(2, 0, 1)[None].copy()})[0][0].transpose(1, 2, 0)[..., ::-1]
            out[y * 4:(y + hh) * 4, x * 4:(x + ww) * 4] = r[bordo * 4:(bordo + hh) * 4, bordo * 4:(bordo + ww) * 4] * 255
    out = np.clip(out, 0, 255); orig = img.astype('f4')
    for _ in range(3):  # fedeltà: rimpicciolita, l'immagine deve tornare uguale all'originale
        diff = orig - cv2.resize(out, (w, h), interpolation=cv2.INTER_AREA)
        out += cv2.resize(diff, (w * 4, h * 4), interpolation=cv2.INTER_CUBIC)
    out = np.clip(out, 0, 255)
    return cv2.resize(out, (lato, lato), interpolation=cv2.INTER_AREA).round().astype('u1')

os.makedirs(os.path.join(CARTE, 'hd'), exist_ok=True)
inizio = time.time(); fatte = gia = errori = rimaste = 0
for f in sorted(glob.glob(os.path.join(CARTE, 'art', '*.jpg'))):
    dest = os.path.join(CARTE, 'hd', os.path.basename(f)[:-4] + '.webp')
    if os.path.exists(dest) and os.path.getsize(dest) > 1000: gia += 1; continue
    if time.time() - inizio > LIMITE: rimaste += 1; continue
    try:
        img = cv2.imread(f, cv2.IMREAD_COLOR)
        if img is None: raise ValueError('immagine illeggibile')
        s = min(img.shape[:2]); y0 = (img.shape[0] - s) // 2; x0 = (img.shape[1] - s) // 2; img = img[y0:y0 + s, x0:x0 + s]
        tmp = dest + '.tmp.webp'
        cv2.imwrite(tmp, ingrandisci(img), [cv2.IMWRITE_WEBP_QUALITY, 88]); os.replace(tmp, dest); fatte += 1
        if fatte % 25 == 0: print(f'{fatte} artwork pronti, {(time.time() - inizio) / fatte:.1f} secondi ciascuno', flush=True)
    except Exception as e: errori += 1; print('saltata', os.path.basename(f), e)
print(f'Artwork: {fatte} ingranditi, {gia} già pronti, {errori} saltati, {rimaste} rimandati')
