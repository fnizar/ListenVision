# Summarise one run folder from run_device_eval.ps1 into summary.json and samples_parsed.csv.
# Usage: python evaluation/device/parse_session.py evaluation/device/runs/<run>
import csv, glob, json, os, re, statistics, sys
import xml.etree.ElementTree as ET

run = sys.argv[1]
rows = []
with open(os.path.join(run, 'samples.csv'), encoding='utf-8-sig') as f:
    for r in csv.DictReader(f):
        top = r['top_line'].split()
        rows.append({
            'sample': int(r['sample']), 'time': r['time'],
            'battery_pct': int(r['battery_pct']) if r['battery_pct'] else None,
            'battery_temp_c': int(r['battery_temp_decic']) / 10 if r['battery_temp_decic'] else None,
            'current_now': int(r['current_now']) if r['current_now'].lstrip('-').isdigit() else None,
            'voltage_now': int(r['voltage_now']) if r['voltage_now'].isdigit() else None,
            'app_cpu_pct': float(top[1]) if len(top) > 1 and re.match(r'^[\d.]+$', top[1]) else None,
            'app_res': top[2] if len(top) > 2 else None,
        })
with open(os.path.join(run, 'samples_parsed.csv'), 'w', newline='', encoding='utf-8') as f:
    w = csv.DictWriter(f, fieldnames=list(rows[0]))
    w.writeheader(); w.writerows(rows)

def stats(key):
    v = [r[key] for r in rows if r[key] is not None]
    if not v: return None
    return {'n': len(v), 'first': v[0], 'last': v[-1], 'min': min(v), 'max': max(v),
            'mean': round(statistics.mean(v), 2), 'median': round(statistics.median(v), 2)}

ui = {}
for p in sorted(glob.glob(os.path.join(run, 'ui_*.xml'))):
    texts = [n.get('text') or n.get('content-desc') for n in ET.parse(p).iter('node')]
    ui[os.path.basename(p)] = [t for t in texts if t]

panel = {}
for name, texts in ui.items():
    blob = '\n'.join(texts)
    m = {k: re.search(pat, blob) for k, pat in {
        'fps': r'Processed FPS, ([\d.]+)',
        'inference_ms': r'Inference, (\d+) ms',
        'total_latency_ms': r'Total latency, (\d+) ms',
        'dropped_pct': r'Dropped frames, (\d+)%',
        'detector': r'(YOLOE-11s · 320|YOLOv8n · COCO)',
        'executor': r'(NNAPI requested|CPU fallback)',
    }.items()}
    panel[name] = {k: (v.group(1) if v else None) for k, v in m.items()}
with open(os.path.join(run, 'developer_panel.csv'), 'w', newline='', encoding='utf-8') as f:
    w = csv.writer(f); w.writerow(['ui_dump', 'fps', 'inference_ms', 'total_latency_ms', 'dropped_pct', 'detector', 'executor'])
    for name, v in panel.items():
        w.writerow([name] + [v[k] for k in ('fps', 'inference_ms', 'total_latency_ms', 'dropped_pct', 'detector', 'executor')])

def pstats(key):
    v = [float(p[key]) for p in panel.values() if p[key] is not None]
    return {'n': len(v), 'min': min(v), 'max': max(v), 'mean': round(statistics.mean(v), 2),
            'median': statistics.median(v)} if v else None

thermal, t = [], None
for line in open(os.path.join(run, 'thermal.txt'), encoding='utf-8-sig'):
    if line.startswith('== '):
        t = {'time': line[3:].strip()}; thermal.append(t)
    m = re.search(r'mValue=([\d.]+).*mName=(\w+)', line)
    if m and t is not None: t.setdefault(m.group(2), float(m.group(1)))
with open(os.path.join(run, 'thermal_parsed.csv'), 'w', newline='', encoding='utf-8') as f:
    w = csv.DictWriter(f, fieldnames=['time', 'AP', 'BAT', 'SKIN'], extrasaction='ignore')
    w.writeheader(); w.writerows(thermal)

status, last = [], None
for line in open(os.path.join(run, 'thermal.txt'), encoding='utf-8-sig'):
    if line.startswith('== '): when = line[3:].strip()
    m = re.match(r'Thermal Status: (\d+)', line.strip())
    if m and m.group(1) != last:
        last = m.group(1); status.append((when, int(last)))
with open(os.path.join(run, 'thermal_status_changes.csv'), 'w', newline='', encoding='utf-8') as f:
    w = csv.writer(f); w.writerow(['time', 'thermal_status']); w.writerows(status)

def tstats(key):
    v = [r[key] for r in thermal if key in r]
    return {'n': len(v), 'first': v[0], 'last': v[-1], 'min': min(v), 'max': max(v)} if v else None

backend = []
lr = os.path.join(run, 'logcat_relevant.txt')
if os.path.exists(lr):
    for line in open(lr, encoding='utf-8-sig', errors='replace'):
        if re.search(r'nnapi|NNAPI|XNNPACK|delegate|TfLite|tflite', line):
            backend.append(line.strip())

summary = {'samples': len(rows), 'battery_pct': stats('battery_pct'), 'battery_temp_c': stats('battery_temp_c'),
           'current_now': stats('current_now'), 'app_cpu_pct': stats('app_cpu_pct'),
           'thermal_c': {k: tstats(k) for k in ('AP', 'BAT', 'SKIN')}, 'thermal_status_changes': status,
           'developer_panel': {k: pstats(k) for k in ('fps', 'inference_ms', 'total_latency_ms', 'dropped_pct')}, 'backend_log_lines': len(backend), 'backend_log_examples': backend[:40]}
json.dump(summary, open(os.path.join(run, 'summary.json'), 'w', encoding='utf-8'), indent=2)
with open(os.path.join(run, 'ui_text.json'), 'w', encoding='utf-8') as f:
    json.dump(ui, f, indent=2)
print(json.dumps({k: v for k, v in summary.items() if k != 'developer_panel'}, indent=2))
