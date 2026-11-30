"""Per-category metrics from detect_eval.py output.

Operating point = the app's own threshold (COCO 0.60, YOLOE 0.30).
TP: same guidance category, IoU >= 0.5, each ground-truth object matched once
(greedy by score). Matches to VOC 'difficult' objects are ignored.
FP types: duplicate (overlaps an already matched same-category object),
wrong_class (overlaps an object of another class), mislocalised
(0.1 <= IoU < 0.5 with a same-category object), background (anything else).
AP50 is computed from detections scoring >= 0.10 (lower scores were not kept).
"""
import json, sys, csv, os
import numpy as np

CATS = ['person', 'vehicle', 'bicycle', 'chair', 'table']
THR = {'coco': 0.60, 'yoloe': 0.30}
SIZE_BINS = [(0, 0.01, 'small(<1% of image)'), (0.01, 0.1, 'medium(1-10%)'), (0.1, 1.01, 'large(>10%)')]


def iou(a, b):
    ix = max(0.0, min(a[2], b[2]) - max(a[0], b[0])); iy = max(0.0, min(a[3], b[3]) - max(a[1], b[1]))
    inter = ix * iy; u = (a[2] - a[0]) * (a[3] - a[1]) + (b[2] - b[0]) * (b[3] - b[1]) - inter
    return inter / u if u > 0 else 0.0


def match_image(gt, dets, thr):
    """Returns per-detection outcome and per-gt matched flag."""
    dets = sorted([d for d in dets if d['score'] >= thr], key=lambda d: -d['score'])
    matched = [False] * len(gt)
    outcomes = []
    for d in dets:
        best, bi = 0.0, -1
        for j, g in enumerate(gt):
            if g['category'] != d['category'] or matched[j]:
                continue
            v = iou(d['box'], g['box'])
            if v > best:
                best, bi = v, j
        if best >= 0.5:
            matched[bi] = True
            outcomes.append((d, 'ignored' if gt[bi]['difficult'] else 'tp'))
            continue
        same = [iou(d['box'], g['box']) for g in gt if g['category'] == d['category']]
        if any(v >= 0.5 for v in same):
            outcomes.append((d, 'fp_duplicate'))
        elif any(iou(d['box'], g['box']) >= 0.5 for g in gt):
            hit = max(gt, key=lambda g: iou(d['box'], g['box']))
            outcomes.append((d, 'ignored' if hit['difficult'] and hit['category'] == d['category'] else 'fp_wrong_class:' + hit['raw']))
        elif any(v >= 0.1 for v in same):
            outcomes.append((d, 'fp_mislocalised'))
        else:
            outcomes.append((d, 'fp_background'))
    return outcomes, matched


def ap50(rows, cat):
    scores, tps, npos = [], [], 0
    for r in rows:
        gt = r['gt']
        npos += sum(1 for g in gt if g['category'] == cat and not g['difficult'])
        dets = [d for d in r['dets'] if d['category'] == cat]
        out, _ = match_image(gt, dets, 0.0)
        for d, o in out:
            if o == 'ignored':
                continue
            scores.append(d['score']); tps.append(o == 'tp')
    if npos == 0:
        return float('nan'), [], []
    order = np.argsort(-np.array(scores)); tp = np.array(tps)[order]
    ctp = np.cumsum(tp); cfp = np.cumsum(~tp)
    rec = ctp / npos; prec = ctp / np.maximum(ctp + cfp, 1)
    mrec = np.concatenate([[0], rec, [1]]); mpre = np.concatenate([[1], prec, [0]])
    for i in range(len(mpre) - 2, -1, -1):
        mpre[i] = max(mpre[i], mpre[i + 1])
    idx = np.where(mrec[1:] != mrec[:-1])[0]
    return float(np.sum((mrec[idx + 1] - mrec[idx]) * mpre[idx + 1])), rec.tolist(), prec.tolist()


def evaluate(path, model):
    rows = [json.loads(l) for l in open(path)]
    thr = THR[model]
    per = {c: dict(tp=0, fn=0, fp=0, fp_duplicate=0, fp_wrong_class=0, fp_mislocalised=0, fp_background=0) for c in CATS}
    extra = {}
    wrong = {}
    size_stats = {c: {b[2]: [0, 0] for b in SIZE_BINS} for c in CATS}
    for r in rows:
        gt = r['gt']
        out, matched = match_image(gt, r['dets'], thr)
        for d, o in out:
            c = d['category']
            if c not in per:
                extra.setdefault(c, 0); extra[c] += 1
                continue
            if o == 'tp':
                per[c]['tp'] += 1
            elif o.startswith('fp'):
                per[c]['fp'] += 1
                key = o.split(':')[0]; per[c][key] += 1
                if ':' in o:
                    wrong.setdefault((c, o.split(':')[1]), 0); wrong[(c, o.split(':')[1])] += 1
        for g, m in zip(gt, matched):
            if g['category'] in per and not g['difficult']:
                area = (g['box'][2] - g['box'][0]) * (g['box'][3] - g['box'][1])
                b = next(b[2] for b in SIZE_BINS if b[0] <= area < b[1])
                size_stats[g['category']][b][0] += 1
                if m:
                    size_stats[g['category']][b][1] += 1
                else:
                    per[g['category']]['fn'] += 1
    table = []
    curves = {}
    for c in CATS:
        p = per[c]; tp, fp, fn = p['tp'], p['fp'], p['fn']
        prec = tp / (tp + fp) if tp + fp else float('nan'); rec = tp / (tp + fn) if tp + fn else float('nan')
        f1 = 2 * prec * rec / (prec + rec) if tp else 0.0
        ap, rr, pp = ap50(rows, c); curves[c] = (rr, pp)
        table.append(dict(category=c, gt_objects=tp + fn, tp=tp, fn=fn, fp=fp, precision=prec, recall=rec, f1=f1, ap50=ap,
                          fp_duplicate=p['fp_duplicate'], fp_wrong_class=p['fp_wrong_class'],
                          fp_mislocalised=p['fp_mislocalised'], fp_background=p['fp_background']))
    return dict(images=len(rows), threshold=thr, table=table, size=size_stats,
                wrong_class=sorted(((k[0], k[1], v) for k, v in wrong.items()), key=lambda x: -x[2]),
                untested_category_detections=extra, curves=curves)


if __name__ == '__main__':
    raw, outdir = sys.argv[1], sys.argv[2]
    os.makedirs(outdir, exist_ok=True)
    summary = {}
    for model in ['coco', 'yoloe']:
        for ds in ['voc2007test', 'coco128']:
            p = f'{raw}/{model}_{ds}_detections.jsonl'
            if not os.path.exists(p):
                continue
            r = evaluate(p, model)
            with open(f'{outdir}/{model}_{ds}_per_category.csv', 'w', newline='') as f:
                w = csv.DictWriter(f, fieldnames=list(r['table'][0].keys())); w.writeheader()
                for row in r['table']:
                    w.writerow({k: (round(v, 4) if isinstance(v, float) else v) for k, v in row.items()})
            with open(f'{outdir}/{model}_{ds}_recall_by_size.csv', 'w') as f:
                f.write('category,size_bin,gt_objects,detected,recall\n')
                for c, bins in r['size'].items():
                    for b, (n, k) in bins.items():
                        f.write(f'{c},{b},{n},{k},{(k / n if n else float("nan")):.4f}\n')
            with open(f'{outdir}/{model}_{ds}_wrong_class_fp.csv', 'w') as f:
                f.write('predicted_category,overlapped_ground_truth_class,count\n')
                for a, b, n in r['wrong_class']:
                    f.write(f'{a},{b},{n}\n')
            json.dump({k: v for k, v in r.items() if k != 'curves'}, open(f'{outdir}/{model}_{ds}_summary.json', 'w'), indent=1, default=str)
            json.dump(r['curves'], open(f'{outdir}/{model}_{ds}_pr_curves.json', 'w'))
            summary[f'{model}_{ds}'] = r
            print(model, ds, r['images'], 'images; extra-category detections:', r['untested_category_detections'])
            for row in r['table']:
                print('  ', {k: (round(v, 3) if isinstance(v, float) else v) for k, v in row.items()})
