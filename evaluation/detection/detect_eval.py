"""Offline detection evaluation that reproduces the app's preprocessing and decoding.

Mirrors lib/services/yolo_frame_processor.dart: aspect-preserving resize with
centre-pixel nearest-neighbour sampling, centred letterbox filled with 114/255,
RGB in [0, 1], per-anchor arg-max class score, model confidence threshold,
category whitelist, class-aware NMS at IoU 0.45, at most 30 boxes.

Ground truth: PASCAL VOC 2007 test (held out) or COCO128 (YOLO txt labels).
A detection is a true positive when its guidance category equals a ground-truth
object's category and IoU >= 0.5 (greedy, highest score first). VOC objects
marked 'difficult' are ignored: matching one is neither TP nor FP.
"""
import json, sys, time, math, csv, os
import xml.etree.ElementTree as ET
import numpy as np
from PIL import Image
from ai_edge_litert.interpreter import Interpreter

COCO_LABELS = [l.strip() for l in open(os.path.join(os.path.dirname(__file__), 'coco_labels.txt'))]
PROMPTS = ['person', 'chair', 'table', 'car', 'bus', 'truck', 'motorcycle', 'bicycle',
           'stairs', 'door', 'glass door', 'pole', 'trash bin', 'wall']
COCO_MAP = {'person': 'person', 'chair': 'chair', 'dining table': 'table', 'bicycle': 'bicycle',
            'car': 'vehicle', 'bus': 'vehicle', 'truck': 'vehicle', 'motorcycle': 'vehicle'}
PROMPT_MAP = {'table': 'table', 'stairs': 'stairs', 'door': 'door', 'glass door': 'door',
              'pole': 'pole', 'trash bin': 'trash bin', 'wall': 'wall'}
def category(label):
    return COCO_MAP.get(label) or PROMPT_MAP.get(label)

MODELS = {
    'coco': dict(path='yolo_model.tflite', labels=COCO_LABELS, thr=0.60, size=640, chw=False),
    'yoloe': dict(path='listenvision_yoloe_320.tflite', labels=PROMPTS, thr=0.30, size=320, chw=True),
}
VOC_MAP = {'person': 'person', 'chair': 'chair', 'diningtable': 'table', 'bicycle': 'bicycle',
           'car': 'vehicle', 'bus': 'vehicle', 'motorbike': 'vehicle'}
EVAL_CATS = ['person', 'vehicle', 'bicycle', 'chair', 'table']


def preprocess(img, edge, chw):
    src = np.asarray(img.convert('RGB'), dtype=np.float32) / 255.0
    sh, sw = src.shape[:2]
    scale = min(edge / sw, edge / sh)
    rw, rh = round(sw * scale), round(sh * scale)
    left, top = (edge - rw) // 2, (edge - rh) // 2
    sx = np.clip(np.floor((np.arange(rw) + 0.5) * sw / rw).astype(int), 0, sw - 1)
    sy = np.clip(np.floor((np.arange(rh) + 0.5) * sh / rh).astype(int), 0, sh - 1)
    canvas = np.full((edge, edge, 3), 114 / 255, dtype=np.float32)
    canvas[top:top + rh, left:left + rw] = src[sy][:, sx]
    if chw:
        canvas = canvas.transpose(2, 0, 1)
    return canvas[None], (left, top, rw, rh)


def iou(a, b):
    ix = max(0.0, min(a[2], b[2]) - max(a[0], b[0]))
    iy = max(0.0, min(a[3], b[3]) - max(a[1], b[1]))
    inter = ix * iy
    u = (a[2] - a[0]) * (a[3] - a[1]) + (b[2] - b[0]) * (b[3] - b[1]) - inter
    return inter / u if u > 0 else 0.0


def decode(out, geom, m, thr):
    left, top, rw, rh = geom
    edge = m['size']; labels = m['labels']; nc = len(labels)
    scores = out[4:4 + nc]
    cls = scores.argmax(0); conf = scores.max(0)
    keep = np.where(conf >= thr)[0]
    cands = []
    for i in keep:
        label = labels[cls[i]]
        if category(label) is None:
            continue
        cx, cy, w, h = out[0, i] * edge, out[1, i] * edge, out[2, i] * edge, out[3, i] * edge
        x1 = float(min(max((cx - w / 2 - left) / rw, 0), 1)); y1 = float(min(max((cy - h / 2 - top) / rh, 0), 1))
        x2 = float(min(max((cx + w / 2 - left) / rw, 0), 1)); y2 = float(min(max((cy + h / 2 - top) / rh, 0), 1))
        if x2 <= x1 or y2 <= y1:
            continue
        cands.append((float(conf[i]), int(cls[i]), [x1, y1, x2, y2]))
    cands.sort(key=lambda c: -c[0])
    kept = []
    for c in cands:
        if not any(k[1] == c[1] and iou(k[2], c[2]) > 0.45 for k in kept):
            kept.append(c)
        if len(kept) >= 30:
            break
    return [dict(score=s, label=labels[c], category=category(labels[c]), box=b) for s, c, b in kept]


def voc_items(root):
    ids = open(f'{root}/ImageSets/Main/test.txt').read().split()
    for i in ids:
        t = ET.parse(f'{root}/Annotations/{i}.xml').getroot()
        W = float(t.find('size/width').text); H = float(t.find('size/height').text)
        objs = []
        for o in t.findall('object'):
            name = o.find('name').text
            bb = o.find('bndbox')
            box = [(float(bb.find('xmin').text) - 1) / W, (float(bb.find('ymin').text) - 1) / H,
                   float(bb.find('xmax').text) / W, float(bb.find('ymax').text) / H]
            objs.append(dict(raw=name, category=VOC_MAP.get(name), box=box,
                             difficult=o.find('difficult').text == '1'))
        yield i, f'{root}/JPEGImages/{i}.jpg', objs


def coco128_items(root):
    imgdir = f'{root}/images/train2017'
    for f in sorted(os.listdir(imgdir)):
        lab = f'{root}/labels/train2017/{f[:-4]}.txt'
        objs = []
        if os.path.exists(lab):
            for line in open(lab):
                c, x, y, w, h = line.split()[:5]
                x, y, w, h = map(float, (x, y, w, h)); name = COCO_LABELS[int(c)]
                objs.append(dict(raw=name, category=category(name) if name in COCO_MAP else None,
                                 box=[x - w / 2, y - h / 2, x + w / 2, y + h / 2], difficult=False))
        yield f[:-4], f'{imgdir}/{f}', objs


def run(model_key, dataset, root, outdir, sweep_thr):
    m = MODELS[model_key]
    it = Interpreter(model_path=m['path'], num_threads=2); it.allocate_tensors()
    inp = it.get_input_details()[0]['index']
    nout = 4 + len(m['labels']) + (32 if model_key == 'yoloe' else 0)
    anchors = 8400 if m['size'] == 640 else 2100
    oi = [d['index'] for d in it.get_output_details() if list(d['shape'][1:]) == [nout, anchors]][0]
    items = voc_items(root) if dataset == 'voc2007test' else coco128_items(root)
    os.makedirs(outdir, exist_ok=True)
    raw = open(f'{outdir}/{model_key}_{dataset}_detections.jsonl', 'w')
    n = 0
    for img_id, path, objs in items:
        img = Image.open(path)
        x, geom = preprocess(img, m['size'], m['chw'])
        it.set_tensor(inp, x); it.invoke()
        out = it.get_tensor(oi)[0]
        dets = decode(out, geom, m, sweep_thr)  # low threshold; operating point applied later
        raw.write(json.dumps(dict(id=img_id, size=img.size, gt=objs, dets=dets)) + '\n')
        n += 1
        if n % 500 == 0:
            print(model_key, dataset, n, flush=True)
    raw.close()
    print('done', model_key, dataset, n)


if __name__ == '__main__':
    run(sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4], float(sys.argv[5]))
