# Figures and markdown tables for CP2 from saved raw outputs only.
# Usage (project root): python evaluation/results/make_figures.py
import csv, glob, json, os, textwrap
from datetime import datetime
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.colors import LinearSegmentedColormap

ROOT = 'evaluation/results'
RUNS = 'evaluation/device/runs'
FIG, TAB = f'{ROOT}/figures', f'{ROOT}/tables'
os.makedirs(FIG, exist_ok=True); os.makedirs(TAB, exist_ok=True)
BLUE, ORANGE, AQUA = '#2a78d6', '#eb6834', '#1baf7a'
INK, INK2, GRID, SURFACE = '#0b0b0b', '#52514e', '#e5e4e0', '#ffffff'
SEQ = LinearSegmentedColormap.from_list('blue', ['#cde2fb', '#86b6ef', '#2a78d6', '#1c5cab', '#0d366b'])
plt.rcParams.update({'font.family': 'DejaVu Sans', 'font.size': 9, 'axes.edgecolor': GRID, 'axes.labelcolor': INK2,
                     'xtick.color': INK2, 'ytick.color': INK2, 'axes.titlesize': 10, 'axes.titleweight': 'bold',
                     'axes.titlecolor': INK, 'axes.spines.top': False, 'axes.spines.right': False,
                     'axes.grid': True, 'grid.color': GRID, 'grid.linewidth': 0.6, 'axes.axisbelow': True,
                     'figure.facecolor': SURFACE, 'savefig.dpi': 200, 'savefig.bbox': 'tight'})

def rows(path):
    with open(path, encoding='utf-8-sig') as f: return list(csv.DictReader(f))

def save(fig, name, source, label):
    fig.text(0.01, -0.02, textwrap.fill(f'{label}. Source: {source}', 120), fontsize=7, color=INK2, ha='left', va='top')
    fig.savefig(f'{FIG}/{name}'); plt.close(fig); print('wrote', name)

def table(name, header, body, note):
    lines = [f'<!-- {note} -->', '| ' + ' | '.join(header) + ' |', '|' + '---|' * len(header)]
    lines += ['| ' + ' | '.join(str(c) for c in r) + ' |' for r in body]
    open(f'{TAB}/{name}', 'w', encoding='utf-8').write('\n'.join(lines) + '\n'); print('wrote', name)

# Physical-device runs used in the report (commit 0830e91, recorded as 877153c; see results/provenance.txt)
SESSION_YOLOE = f'{RUNS}/20261130-133849-session'   # Developer mode on, USB
SESSION_COCO = f'{RUNS}/20261130-142027-session'             # Developer mode on, USB
SESSION_YOLOE_PANEL_OFF = f'{RUNS}/20261130-133031-session'
BATTERY = f'{RUNS}/20261130-135353-battery'         # Wi-Fi ADB, unplugged

def rel(path):
    return os.path.relpath(path, 'evaluation').replace(os.sep, '/')

# T1 automated tests
c = {'success': 0, 'failure': 0, 'error': 0, 'skipped': 0}
for line in open(f'{ROOT}/automated/flutter_test_report.json', encoding='utf-8'):
    if not line.startswith('{'): continue
    e = json.loads(line)
    if e.get('type') == 'testDone' and not e.get('hidden'):
        c['skipped' if e.get('skipped') else e['result']] += 1
table('T1_automated_tests.md', ['Passed', 'Failed', 'Errors', 'Skipped', 'Total'],
      [[c['success'], c['failure'], c['error'], c['skipped'], sum(c.values())]],
      'Automated software test. Source: results/automated/flutter_test_report.json')

# D3 band agreement vs box-height error
sim = f'{ROOT}/simulated'
d3 = rows(f'{sim}/D3_box_error_band_agreement.csv')
fig, ax = plt.subplots(figsize=(5.5, 3.2))
x = [f"{float(r['box_height_error_pct']):+.0f}%" for r in d3]
y = [float(r['band_correct_pct']) for r in d3]
ax.bar(x, y, color=BLUE, width=0.6)
for i, v in enumerate(y): ax.text(i, v + 1, f'{v:.1f}', ha='center', fontsize=8, color=INK)
ax.set_ylim(0, 108); ax.set_ylabel('Distance band correct (%)'); ax.set_xlabel('Detector box-height error')
ax.set_title('Distance band agreement under box-height error (D3)'); ax.grid(axis='x', visible=False)
save(fig, 'F4_distance_band_vs_box_error.png', 'results/simulated/D3_box_error_band_agreement.csv', 'Simulated-input evaluation')
table('T2_distance_box_error.md', ['Box error', 'Distances', 'Band correct', 'Correct %', 'Too close', 'Too far'],
      [[r['box_height_error_pct'], r['distances_tested'], r['band_correct'], f"{float(r['band_correct_pct']):.1f}",
        r['reported_too_close'], r['reported_too_far']] for r in d3],
      'Simulated-input evaluation. Source: results/simulated/D3_box_error_band_agreement.csv')

# D4 ground-contact band correctness heatmap
d4 = rows(f'{sim}/D4_ground_contact.csv')
hs = sorted({float(r['true_camera_height_m']) for r in d4}); ps = sorted({float(r['pitch_down_deg']) for r in d4})
grid = [[0.0] * len(ps) for _ in hs]
for i, h in enumerate(hs):
    for j, p in enumerate(ps):
        cell = [r for r in d4 if float(r['true_camera_height_m']) == h and float(r['pitch_down_deg']) == p]
        grid[i][j] = 100 * sum(r['band_correct'] == 'true' for r in cell) / len(cell)
fig, ax = plt.subplots(figsize=(5.2, 3.4))
im = ax.imshow(grid, cmap=SEQ, vmin=0, vmax=100, aspect='auto')
ax.set_xticks(range(len(ps)), [f'{p:+.0f}°' for p in ps]); ax.set_yticks(range(len(hs)), [f'{h:.1f} m' for h in hs])
for i in range(len(hs)):
    for j in range(len(ps)):
        ax.text(j, i, f'{grid[i][j]:.0f}', ha='center', va='center', fontsize=8, color='white' if grid[i][j] > 55 else INK)
ax.grid(False); ax.set_xlabel('Camera pitch down (°), simulated'); ax.set_ylabel('True camera height')
ax.set_title('Ground-contact distance: band correct (%) (D4)')
fig.colorbar(im, ax=ax, shrink=0.8).outline.set_visible(False)
save(fig, 'F5_ground_contact_band_heatmap.png', 'results/simulated/D4_ground_contact.csv', 'Simulated-input evaluation')

# P1/P2 prioritisation
p1 = rows(f'{sim}/P1_priority_scenarios.csv')
summ = []
for pol in ('tiered', 'additive'):
    s = [r for r in p1 if r['policy'] == pol]
    summ.append([pol, len(s), sum(r['matches_reference'] == 'true' for r in s), sum(r['order_invariant'] == 'true' for r in s),
                 ', '.join(r['scenario'] for r in s if r['matches_reference'] != 'true') or 'none'])
table('T3_priority_scenarios.md', ['Policy', 'Scenarios', 'Matches expected', 'Order invariant', 'Mismatched'], summ,
      'Simulated-input evaluation. Source: results/simulated/P1_priority_scenarios.csv')
p2 = rows(f'{sim}/P2_priority_noise_robustness.csv')
sc = sorted({r['scenario'] for r in p2})
fig, ax = plt.subplots(figsize=(7.2, 3.4))
for pol, col, mk, off in (('tiered', BLUE, 'o', -0.15), ('additive', ORANGE, 's', 0.15)):
    v = {r['scenario']: float(r['acceptable_selection_pct']) for r in p2 if r['policy'] == pol}
    ax.scatter([i + off for i in range(len(sc))], [v[s] for s in sc], s=28, color=col, marker=mk, label=pol,
               edgecolor=SURFACE, linewidth=1, zorder=3)
ax.set_xticks(range(len(sc)), sc, rotation=90); ax.set_ylim(-5, 105)
ax.set_ylabel('Acceptable selection (%)'); ax.set_title('Priority choice under simulated detector noise, 500 trials each (P2)')
ax.legend(frameon=False, loc='lower left', ncol=2, handletextpad=0.3, markerscale=1.2)
save(fig, 'F6_priority_noise_robustness.png', 'results/simulated/P2_priority_noise_robustness.csv', 'Simulated-input evaluation')
table('T4_priority_noise.md', ['Scenario', 'Policy', 'Trials', 'Same selection %', 'Acceptable %'],
      [[r['scenario'], r['policy'], r['trials'], f"{float(r['same_selection_pct']):.1f}", f"{float(r['acceptable_selection_pct']):.1f}"] for r in p2],
      'Simulated-input evaluation. Source: results/simulated/P2_priority_noise_robustness.csv')

# Device runs
def minutes(rs):
    t0 = datetime.fromisoformat(rs[0]['time'][:26])
    return [(datetime.fromisoformat(r['time'][:26]) - t0).total_seconds() / 60 for r in rs]

def thermal_fig(run, name, title, label):
    th = rows(f'{run}/thermal_parsed.csv'); m = minutes(th)
    fig, ax = plt.subplots(figsize=(5.8, 3.2))
    for key, col in (('AP', BLUE), ('SKIN', ORANGE), ('BAT', AQUA)):
        v = [float(r[key]) for r in th]
        ax.plot(m, v, color=col, linewidth=2)
        ax.text(m[-1] * 1.02, v[-1], f'{key} {v[-1]:.1f}°C', color=INK, fontsize=8, va='center')
    ax.set_xlabel('Minutes since guidance started'); ax.set_ylabel('Temperature (°C)')
    ax.set_title(title); ax.set_xlim(0, m[-1] * 1.22)
    save(fig, name, f'{rel(run)}/thermal_parsed.csv', label)
    return th

thermal_rows, status_rows = [], []
for run, name, title, label in (
        (SESSION_YOLOE, 'F7_thermal_session_yoloe.png', 'Phone temperature, 5-min YOLOE session', 'Physical-device measurement, USB connected'),
        (SESSION_COCO, 'F7_thermal_session_coco.png', 'Phone temperature, 5-min COCO session', 'Physical-device measurement, USB connected'),
        (BATTERY, 'F7_thermal_battery_yoloe.png', 'Phone temperature, 20-min YOLOE battery run', 'Physical-device measurement, Wi-Fi ADB, unplugged')):
    if not os.path.exists(f'{run}/thermal_parsed.csv'): continue
    th = thermal_fig(run, name, title, label)
    for k in ('AP', 'SKIN', 'BAT'):
        v = [float(r[k]) for r in th]; thermal_rows.append([rel(run), k, v[0], v[-1], max(v)])
    for r in rows(f'{run}/thermal_status_changes.csv'):
        status_rows.append([rel(run), r['time'][11:19], r['thermal_status']])
table('T5_device_thermal.md', ['Run', 'Sensor', 'First (°C)', 'Last (°C)', 'Max (°C)'], thermal_rows,
      'Physical-device measurement. Source: device/runs/<run>/thermal_parsed.csv')
table('T8_thermal_status_changes.md', ['Run', 'Time', 'Thermal status reached'], status_rows,
      'Physical-device measurement. 0 none, 1 light, 2 moderate, 3 severe, 4 critical. Source: device/runs/<run>/thermal_status_changes.csv')

# Developer readout, transcribed from screenshots
panel = {}
for det, run in (('YOLOE-11s 320', SESSION_YOLOE), ('YOLOv8n COCO', SESSION_COCO)):
    if os.path.exists(f'{run}/developer_panel_transcribed.csv'):
        panel[det] = (run, rows(f'{run}/developer_panel_transcribed.csv'))

def med(v):
    v = sorted(v); n = len(v)
    return v[n // 2] if n % 2 else (v[n // 2 - 1] + v[n // 2]) / 2

body = []
for det, (run, rs) in panel.items():
    for key, lab in (('processed_fps', 'Processed FPS'), ('inference_ms', 'Inference (ms)'),
                     ('total_latency_ms', 'Total latency (ms)'), ('dropped_frames_pct', 'Dropped frames (%)')):
        v = [float(r[key]) for r in rs]
        body.append([det, lab, len(v), f'{med(v):g}', f'{min(v):g}–{max(v):g}', rel(run)])
table('T7_developer_readout.md', ['Detector', 'Measure', 'Readings', 'Median', 'Range', 'Run'], body,
      'Physical-device measurement; values transcribed from screenshots of the in-app developer readout (crops in <run>/readout_crops/)')
for key, lab, name in (('total_latency_ms', 'Total latency (ms)', 'F9_latency_yoloe_vs_coco.png'),
                       ('processed_fps', 'Processed frames per second', 'F10_fps_yoloe_vs_coco.png')):
    if not panel: break
    fig, ax = plt.subplots(figsize=(5.8, 3.0))
    for (det, (run, rs)), col, mk in zip(panel.items(), (BLUE, ORANGE), ('o', 's')):
        m = minutes([{'time': r['sample_time']} for r in rs]); v = [float(r[key]) for r in rs]
        ax.plot(m, v, color=col, linewidth=2, marker=mk, markersize=6, markeredgecolor=SURFACE, label=det)
    ax.set_xlabel('Minutes since guidance started'); ax.set_ylabel(lab); ax.set_ylim(bottom=0)
    ax.legend(frameon=False, loc='lower right', ncol=2); ax.set_title(f'{lab}: YOLOE vs COCO build')
    save(fig, name, ', '.join(f'{rel(r)}/developer_panel_transcribed.csv' for r, _ in panel.values()),
         'Physical-device measurement, USB connected, values transcribed from screenshots')

# Battery run
if os.path.exists(f'{BATTERY}/battery_summary.json'):
    sp = rows(f'{BATTERY}/samples_unplugged.csv'); m = minutes(sp)
    fig, ax = plt.subplots(figsize=(5.8, 3.0))
    ax.step(m, [int(r['battery_pct']) for r in sp], where='post', color=BLUE, linewidth=2)
    ax.yaxis.get_major_locator().set_params(integer=True)
    ax.set_xlabel('Minutes since guidance started'); ax.set_ylabel('Battery level (%)')
    ax.set_title('Battery level during YOLOE guidance, cable unplugged')
    save(fig, 'F8_battery_level_yoloe.png', f'{rel(BATTERY)}/samples_unplugged.csv', 'Physical-device measurement, Wi-Fi ADB')
    b = json.load(open(f'{BATTERY}/battery_summary.json', encoding='utf-8'))
    table('T6_battery_yoloe.md', ['Measure', 'Value'],
          [['Window (min)', b['window_minutes']], ['Samples', b['samples']],
           ['Battery level', f"{b['battery_pct_first']}% to {b['battery_pct_last']}% (drop {b['battery_pct_drop']} points)"],
           ['Charge counter (mAh)', '3920 to 3296 (battery_charge_counter.txt)'],
           ['current_now mean / median (mA, negative = discharge)', f"{b['current_now_mA_mean']} / {b['current_now_mA_median']}"],
           ['App CPU mean (% of one core, 8 cores)', b['app_cpu_pct_of_one_core_mean']]],
          f'Physical-device measurement, Wi-Fi ADB, cable unplugged, Developer mode off. Source: {rel(BATTERY)}/battery_summary.json')

# CPU per run
cpu = []
for run in (SESSION_YOLOE_PANEL_OFF, SESSION_YOLOE, SESSION_COCO, BATTERY):
    if os.path.exists(f'{run}/summary.json'):
        c = json.load(open(f'{run}/summary.json', encoding='utf-8'))['app_cpu_pct']
        cpu.append([rel(run), c['n'], c['mean'], c['median'], c['min'], c['max']])
table('T9_app_cpu.md', ['Run', 'Samples', 'Mean %', 'Median %', 'Min %', 'Max %'], cpu,
      'Physical-device measurement; top %CPU of the app process, 100% = one of 8 cores. Source: <run>/summary.json')
