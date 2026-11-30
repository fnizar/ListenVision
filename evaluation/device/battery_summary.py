# Battery-phase summary limited to the unplugged window.
# Usage: python evaluation/device/battery_summary.py <run folder> [plug-in time ISO, from batterystats history]
import csv, json, os, re, statistics, sys
from datetime import datetime

run = sys.argv[1]
cutoff = datetime.fromisoformat(sys.argv[2]) if len(sys.argv) > 2 else datetime.max
with open(os.path.join(run, 'samples_parsed.csv'), encoding='utf-8') as f:
    rows = [r for r in csv.DictReader(f) if datetime.fromisoformat(r['time'][:26]).replace(tzinfo=None) < cutoff]
with open(os.path.join(run, 'samples_unplugged.csv'), 'w', newline='', encoding='utf-8') as f:
    w = csv.DictWriter(f, fieldnames=list(rows[0])); w.writeheader(); w.writerows(rows)

t0, t1 = (datetime.fromisoformat(rows[i]['time'][:26]) for i in (0, -1))
cur = [int(r['current_now']) for r in rows]
cpu = [float(r['app_cpu_pct']) for r in rows if r['app_cpu_pct']]
hist = open(os.path.join(run, 'batterystats_full.txt'), encoding='utf-8-sig', errors='replace').read()
charges = [(m.group(1), int(m.group(2))) for m in re.finditer(r'^\s+(\S+) \(\d+\) \d+ .*?charge=(\d+)', hist, re.M)]
plug_line = re.search(r'^\s+(\S+) \(\d+\) \d+ status=charging plug=\w+.*charge=(\d+)', hist, re.M)
summary = {
    'window_start_sample': rows[0]['time'], 'window_end_sample': rows[-1]['time'],
    'window_minutes': round((t1 - t0).total_seconds() / 60, 2), 'samples': len(rows),
    'battery_pct_first': int(rows[0]['battery_pct']), 'battery_pct_last': int(rows[-1]['battery_pct']),
    'battery_pct_drop': int(rows[0]['battery_pct']) - int(rows[-1]['battery_pct']),
    'current_now_mA_mean': round(statistics.mean(cur), 1), 'current_now_mA_median': statistics.median(cur),
    'current_now_mA_min': min(cur), 'current_now_mA_max': max(cur),
    'app_cpu_pct_of_one_core_mean': round(statistics.mean(cpu), 1) if cpu else None,
    'app_cpu_pct_of_one_core_median': statistics.median(cpu) if cpu else None,
    'history_charge_mAh_at_reset': charges[0][1] if charges else None,
    'history_plug_in_offset': plug_line.group(1) if plug_line else None,
    'history_charge_mAh_at_plug_in': int(plug_line.group(2)) if plug_line else None,
    'note': 'current_now sign: negative = discharging (mA, as reported by this phone). Samples after any plug-in excluded.',
}
json.dump(summary, open(os.path.join(run, 'battery_summary.json'), 'w', encoding='utf-8'), indent=2)
print(json.dumps(summary, indent=2))
