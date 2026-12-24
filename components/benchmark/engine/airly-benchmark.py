#!/usr/bin/python3
# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileCopyrightText: 2026 Airly OS
"""Airly Benchmark: measures the desktop, stresses the CPU and GPU, and writes a report.

Only Python's own library is used. Usage: airly-benchmark.py [--quick] [--stress-only] [--name TEXT] [--reports FOLDER]
--events prints one JSON object a line for the Benchmark app instead of bars.
"""
import argparse, csv, glob, html, json, os, shutil, signal, subprocess, sys, threading, time
from datetime import datetime

HERE = os.path.dirname(os.path.abspath(__file__))
TICK = os.sysconf("SC_CLK_TCK")
CPUS = os.cpu_count() or 1
CPU_STOP, GPU_STOP = 100, 95   # degrees C: the load is stopped after 3 seconds at or above this

def read(path, default=None):
    try:
        with open(path) as f: return f.read().strip()
    except OSError: return default

def num(text, scale=1.0):
    try: return float(text) * scale
    except (TypeError, ValueError): return None

def out(cmd, timeout=10):
    try: return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout).stdout.strip()
    except (OSError, subprocess.SubprocessError): return ""

EVENTS = False
def tell(event, **what):
    if EVENTS: print(json.dumps({"event": event, **what}, ensure_ascii=False), flush=True)
def say_(text, **k):
    if not EVENTS: print(text, **k)

# ---------------------------------------------------------------- measuring
class Meter(threading.Thread):
    """Takes one reading a second in the background."""
    def __init__(self):
        super().__init__(daemon=True)
        self.rows, self.phase, self.stop = [], "", threading.Event()
        self.apps, self.gpu_apps, self.hot, self.too_hot = {}, {}, 0, None
        self.start_time = time.monotonic()
        names = {p: read(p + "/name", "") for p in glob.glob("/sys/class/hwmon/hwmon*")}
        self.cpu_temp = next((p + "/temp1_input" for w in ("k10temp", "zenpower", "coretemp")
                              for p, n in names.items() if n == w), None)
        self.fans = [f for p in names for f in sorted(glob.glob(p + "/fan*_input"))]
        self.amd = next((os.path.dirname(p) for p in glob.glob("/sys/class/drm/card*/device/gpu_busy_percent")), None)
        self.rapl = "/sys/class/powercap/intel-rapl:0/energy_uj"
        self.sudo = not os.access(self.rapl, os.R_OK) and bool(out(["sudo", "-n", "cat", self.rapl]))
        self.nv, self.children = None, []
        self.gpu_top = num(out(["nvidia-smi", "--query-gpu=clocks.max.gr", "--format=csv,noheader,nounits"]).split("\n")[0]) if shutil.which("nvidia-smi") else None
        if shutil.which("nvidia-smi"):
            q = "utilization.gpu,temperature.gpu,power.draw,clocks.gr,memory.used"
            self.follow(["nvidia-smi", f"--query-gpu={q}", "--format=csv,noheader,nounits", "-lms", "1000"], self.on_gpu)
            self.follow(["nvidia-smi", "pmon", "-s", "u", "-d", "1"], self.on_gpu_app)
        self.old = self.cpu_times(); self.old_apps = self.app_times(); self.old_t = time.monotonic()
        self.old_energy = self.energy()

    def follow(self, cmd, handler):
        try: p = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
        except OSError: return
        self.children.append(p)
        def loop():
            for line in p.stdout: handler(line)
        threading.Thread(target=loop, daemon=True).start()

    def on_gpu(self, line):
        v = [num(x) for x in line.split(",")]
        if len(v) == 5: self.nv = v

    def on_gpu_app(self, line):
        f = line.split()
        if len(f) >= 10 and f[0].isdigit() and num(f[3]) is not None and self.phase:
            d = self.gpu_apps.setdefault(self.phase, {})
            name = os.path.basename(f[9])
            d[name] = d.get(name, 0) + float(f[3])

    def energy(self):
        return num(out(["sudo", "-n", "cat", self.rapl]) if self.sudo else read(self.rapl))

    @staticmethod
    def cpu_times():
        v = [int(x) for x in read("/proc/stat").splitlines()[0].split()[1:9]]
        return sum(v), v[3] + v[4]

    @staticmethod
    def app_times():
        r = {}
        for p in glob.glob("/proc/[0-9]*/stat"):
            s = read(p)
            if not s: continue
            a, b = s.index("("), s.rindex(")")
            f = s[b + 2:].split()
            r[int(s[:a])] = (s[a + 1:b], int(f[11]) + int(f[12]))
        return r

    def run(self):
        while not self.stop.wait(1.0):
            try: self.sample()
            except Exception as e: say_(f"\n  reading skipped: {e}")

    def sample(self):
        t = time.monotonic(); dt = t - self.old_t
        cur, apps, en = self.cpu_times(), self.app_times(), self.energy()
        total = max(cur[0] - self.old[0], 1)
        mem = {l.split(":")[0]: int(l.split()[1]) for l in read("/proc/meminfo").splitlines()}
        mhz = [num(read(p), 1e-3) for p in glob.glob("/sys/devices/system/cpu/cpu[0-9]*/cpufreq/scaling_cur_freq")]
        mhz = [m for m in mhz if m]
        row = dict(t=round(t - self.start_time, 1), phase=self.phase,
                   cpu=round(100 * (1 - (cur[1] - self.old[1]) / total), 1),
                   cpu_temp=num(read(self.cpu_temp), 1e-3) if self.cpu_temp else None,
                   cpu_mhz=round(sum(mhz) / len(mhz)) if mhz else None, cpu_w=None,
                   mem=round((mem["MemTotal"] - mem["MemAvailable"]) / 1024),
                   gpu=None, gpu_temp=None, gpu_w=None, gpu_mhz=None, gpu_mem=None,
                   igpu=num(read(self.amd + "/gpu_busy_percent")) if self.amd else None,
                   fan=max([num(read(f)) or 0 for f in self.fans], default=None))
        if en is not None and self.old_energy is not None and en >= self.old_energy:
            row["cpu_w"] = round((en - self.old_energy) / 1e6 / dt, 1)
        if self.nv: row.update(zip(("gpu", "gpu_temp", "gpu_w", "gpu_mhz", "gpu_mem"), self.nv))
        elif self.amd:
            row["gpu"] = row["igpu"]
            hw = (glob.glob(self.amd + "/hwmon/hwmon*") or [""])[0]
            row["gpu_temp"] = num(read(hw + "/temp1_input"), 1e-3)
        # A slow GPU looks busy with little work: 80 % of 300 MHz is less than 10 % of 2,500 MHz.
        fast = self.gpu_top and row["gpu_mhz"]
        row["gpu_work"] = row["gpu"] if row["gpu"] is None or not fast else round(row["gpu"] * min(1, row["gpu_mhz"] / self.gpu_top), 1)
        if self.phase:
            self.rows.append(row)
            d = self.apps.setdefault(self.phase, {})
            for pid, (name, ticks) in apps.items():
                used = ticks - self.old_apps.get(pid, (name, 0 if pid not in self.old_apps and self.old_apps else ticks))[1]
                if used > 0: d[name] = d.get(name, 0) + used / TICK
        hot = (row["cpu_temp"] or 0) >= CPU_STOP or (row["gpu_temp"] or 0) >= GPU_STOP
        self.hot = self.hot + 1 if hot else 0
        if self.hot >= 3 and not self.too_hot:
            self.too_hot = f"{self.phase}: CPU {row['cpu_temp']:.0f} °C, GPU {row['gpu_temp'] or 0:.0f} °C"
        self.old, self.old_apps, self.old_t, self.old_energy = cur, apps, t, en

    def close(self):
        self.stop.set()
        for p in self.children: p.terminate()

# ---------------------------------------------------------------- running
class Bench:
    def __init__(self, a):
        self.a, self.children, self.notes, self.scores, self.gpu_name = a, [], [], {}, ""
        self.meter = None
        self.loader = os.path.join(HERE, "airly-load")

    def loader_copy(self):
        d = os.path.join(os.path.expanduser("~/.cache"), "airly-benchmark"); os.makedirs(d, exist_ok=True)
        p = os.path.join(d, "airly-load"); shutil.copyfile(self.loader, p); os.chmod(p, 0o755); self.loader = p

    def phase(self, key, title, secs, loads=(), say=""):
        say_(f"\n\033[1m{title}\033[0m  ({secs} s)" + (f"\n  {say}" if say else ""))
        tell("phase", key=key, title=title.split(". ", 1)[1], seconds=secs, say=say, step=list(PHASES).index(key) + 1, steps=len(PHASES))
        m = self.meter; m.phase = key; t0 = time.monotonic(); procs = []
        for kind, cmd in loads:
            p = subprocess.Popen([self.loader] + cmd, stdout=subprocess.PIPE, text=True,
                                 preexec_fn=(lambda: os.nice(10)) if kind == "cpu" else None)
            procs.append((kind, p)); self.children.append(p)
            got = self.scores.setdefault(key, {}).setdefault(kind, [])
            threading.Thread(target=self.collect, args=(p, got), daemon=True).start()
        while (el := time.monotonic() - t0) < secs:
            r = m.rows[-1] if m.rows else {}
            f = lambda k, u: f"{r[k]:.0f}{u}" if r.get(k) is not None else "-"
            n = int(24 * el / secs)
            tell("tick", done=round(el / secs, 3), cpu=r.get("cpu"), gpu=r.get("gpu"), cpuTemp=r.get("cpu_temp"), gpuTemp=r.get("gpu_temp"))
            say_(f"\r  [{'█' * n}{'░' * (24 - n)}] {100 * el / secs:3.0f}%  CPU {f('cpu', '%')} {f('cpu_temp', '°C')}"
                  f"   GPU {f('gpu', '%')} {f('gpu_temp', '°C')}    ", end="", flush=True)
            if loads and m.too_hot: break
            time.sleep(1 if EVENTS else 0.5)
        for kind, p in procs:
            early = p.poll()
            if early is None: p.terminate()
            elif early != 0: self.notes.append(f"The {kind.upper()} load stopped by itself in “{title}”, so that result is missing.")
            p.wait()
        m.phase = ""
        if loads and m.too_hot:
            say_("\n  Stopped early: too hot."); self.notes.append(f"Load stopped for safety ({m.too_hot}).")
            return False
        say_(f"\r  [{'█' * 24}] 100%" + " " * 45)
        return True

    def collect(self, p, got):
        for line in p.stdout:
            if line.startswith("S "): got.append(float(line[2:]))
            elif line.startswith("I "):
                self.gpu_name = line[2:].strip()

    def open_windows(self):
        """Two Files and two Terminal windows, only ever closed by the process this started."""
        ps = []
        for cmd in (["konsole", "--separate", "--nofork"], ["dolphin", "--new-window", os.path.expanduser("~")]) * 2:
            if shutil.which(cmd[0]):
                ps.append(subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL))
        self.children += ps; time.sleep(4)
        return ps

    def animate(self, pids, secs):
        with open(os.path.join(HERE, "animate.js")) as f: js = f.read()
        return self.kwin("animate", js.replace("PIDS", json.dumps(pids)).replace("STEPS", str(int(secs / 0.9) // 6 * 6)))

    def to_front(self):
        """Brings the Terminal this runs in back over the test windows, so its instructions can be read."""
        pid, up = os.getpid(), []
        while pid > 1:
            up.append(pid); s = read(f"/proc/{pid}/stat") or "0) - 0"; pid = int(s[s.rindex(")") + 2:].split()[1])
        self.kwin("front", f"const up = {json.dumps(up)}; const w = workspace.windowList().filter(w => up.includes(w.pid) && w.normalWindow)[0];"
                           " if (w) { w.minimized = false; workspace.activeWindow = w; workspace.raiseWindow(w); }")

    def kwin(self, name, js):
        path = os.path.join(os.path.dirname(self.loader), name + ".js"); name = "airly-benchmark-" + name
        with open(path, "w") as f: f.write(js)
        call = ["busctl", "--user", "call", "org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting"]
        out(call + ["unloadScript", "s", name])
        r = out(call + ["loadScript", "ss", path, name])
        if not r.startswith("i ") or r == "i -1": return False
        out(call + ["start"])
        return True

    def run(self):
        q, a = (lambda full, quick: quick if a.quick else full), self.a
        # Keeps the screen on and unlocked. It waits for its input to close, so it ends with this program.
        if shutil.which("kde-inhibit"):
            self.children.append(subprocess.Popen(["kde-inhibit", "--power", "--screenSaver", "cat"], stdin=subprocess.PIPE,
                                                  stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL))
        self.loader_copy(); self.meter = Meter(); self.meter.start(); time.sleep(2)
        desktop = "KDE" in os.environ.get("XDG_CURRENT_DESKTOP", "") and os.environ.get("XDG_SESSION_TYPE") == "wayland"
        wins = []
        try:
            self.phase("idle", "1. Resting", q(30, 6), say="Please leave the mouse and keyboard alone.")
            if desktop and not a.stress_only:
                if any(n == "plasma-systemmo" for n, _ in Meter.app_times().values()):
                    self.notes.append("System Monitor was open. Its moving graphs count towards the resting numbers.")
                wins = self.open_windows()
                self.phase("windows", "2. Four windows open, nothing moving", q(20, 6), say="Still hands off.")
                secs = q(33, 11)
                if self.animate([p.pid for p in wins], secs):
                    self.phase("animate", "3. Minimise, Fill and full screen, over and over", secs, say="Windows move by themselves.")
                else: self.notes.append("The window animations could not be started, so that part is missing.")
                self.to_front(); say_("\a", end=""); time.sleep(1.5)
                self.phase("drag", "4. Your turn: grab a window by its title bar and shake it", q(20, 6),
                           say="Keep shaking until the bar is full.")
                for p in wins: p.terminate()
            else: self.notes.append("Desktop part skipped: it needs Airly OS. These are hardware results only.")
            ok = self.phase("cpu1", "5. CPU, one core", q(10, 4), [("cpu", ["cpu", "1", "900"])])
            ok = ok and self.phase("cpu", "6. CPU, every core at full load", q(45, 6), [("cpu", ["cpu", str(CPUS), "900"])], "The fans will get loud. That is normal.")
            ok = ok and self.phase("gpu", "7. GPU at full load", q(45, 6), [("gpu", ["gpu", "900"])])
            ok and self.phase("both", "8. CPU and GPU at full load together", q(90, 6), [("gpu", ["gpu", "900"]), ("cpu", ["cpu", str(CPUS), "900"])])
            self.phase("cool", "9. Cooling down", q(30, 6), say="Hands off again.")
        finally:
            for p in self.children:
                if p.poll() is None: p.terminate()
            self.meter.close()

    def results(self):
        P = {}
        for key in dict.fromkeys(r["phase"] for r in self.meter.rows):
            rows = [r for r in self.meter.rows if r["phase"] == key]
            d = P[key] = {"seconds": len(rows)}
            for k in rows[0]:
                if k in ("t", "phase"): continue
                v = [r[k] for r in rows if r[k] is not None]
                if v: d[k] = round(sum(v) / len(v), 1); d[k + "_max"] = max(v); d[k + "_end"] = v[-1]
            d["apps"] = sorted(((n, round(100 * s / len(rows), 1)) for n, s in self.meter.apps.get(key, {}).items()), key=lambda x: -x[1])[:6]
            d["gpu_apps"] = sorted(((n, round(s / len(rows), 1)) for n, s in self.meter.gpu_apps.get(key, {}).items()), key=lambda x: -x[1])[:4]
            for kind, s in self.scores.get(key, {}).items():
                if len(s) >= 3:
                    n = min(10, max(1, len(s) // 3))   # the end compared with the best stretch
                    best = max(sum(s[i:i + n]) for i in range(len(s) - n + 1))
                    d[kind + "_score"] = round(sum(s) / len(s), 1)
                    d[kind + "_hold"] = round(100 * sum(s[-n:]) / best, 1) if best else None
        return P

# ---------------------------------------------------------------- recommended levels
# phase, reading, what it is, unit, recommended (at most / at least), too much, where the level comes from
LEVELS = [
    ("idle", "cpu", "CPU use while resting", "%", 3, 6, "Airly target"),
    ("idle", "gpu_work", "GPU work while resting", "%", 5, 15, "Airly target"),
    ("idle", "mem", "Memory in use while resting", "MB", 3000, 4500, "Airly target"),
    ("idle", "cpu_temp", "CPU temperature while resting", "°C", 60, 70, "Airly target"),
    ("windows", "cpu", "CPU use, four windows open", "%", 4, 8, "Airly target"),
    ("windows", "gpu_work", "GPU work, four windows open", "%", 10, 20, "Airly target"),
    ("animate", "cpu", "CPU use during window animations", "%", 15, 25, "Airly target"),
    ("animate", "gpu_work", "GPU work during window animations", "%", 40, 60, "Airly target"),
    ("drag", "cpu", "CPU use while shaking a window", "%", 15, 25, "Airly target"),
    ("drag", "gpu_work", "GPU work while shaking a window", "%", 40, 60, "Airly target"),
    ("cpu", "cpu_temp_max", "Hottest CPU, CPU load", "°C", 95, 99, "Below the chip's 105 °C limit"),
    ("cpu", "cpu_hold", "CPU speed kept under load", "%", 90, 75, "Airly target"),
    ("gpu", "gpu_temp_max", "Hottest GPU, GPU load", "°C", 87, 94, "NVIDIA's target for this GPU is 87 °C"),
    ("gpu", "gpu_hold", "GPU speed kept under load", "%", 95, 85, "Airly target"),
    ("both", "cpu_temp_max", "Hottest CPU, both loaded", "°C", 95, 99, "Below the chip's 105 °C limit"),
    ("both", "gpu_temp_max", "Hottest GPU, both loaded", "°C", 87, 94, "NVIDIA's target for this GPU is 87 °C"),
    ("cool", "cpu_temp_end", "CPU temperature after cooling down", "°C", 65, 75, "Airly target"),
]
FIX = {
    "idle": "Something works while nobody uses the desktop. Start with the busiest programs listed under “Resting”.",
    "windows": "Open windows cost too much while nothing moves. Check what redraws behind the glass.",
    "animate": "Minimise, Fill or full screen costs too much. Look at the glass and genie effects first.",
    "drag": "Shaking a window costs too much. Look at the wobble and the glass blur that follows the window.",
    "cpu": "The CPU gets too hot or slows down: fan curve, power profile, or dust in the laptop.",
    "gpu": "The GPU gets too hot or slows down: fan curve, power profile, or dust in the laptop.",
    "both": "Cooling can't keep up when both are loaded: fan curve and power profile.",
    "cool": "The laptop cools down slowly: check what still runs after the test, and the fans.",
}
def judge(P):
    rows = []
    for ph, key, label, unit, good, bad, src in LEVELS:
        v = P.get(ph, {}).get(key)
        up = key.endswith("_hold")
        if v is None: state = "none"
        elif up: state = "good" if v >= good else "warn" if v >= bad else "over"
        else: state = "good" if v <= good else "warn" if v <= bad else "over"
        rows.append(dict(phase=ph, label=label, unit=unit, value=v, good=good, bad=bad, up=up, state=state, src=src))
    return rows

STATE = {"good": ("✓", "Good"), "warn": ("▲", "Above recommended"), "over": ("✕", "Too much"), "none": ("–", "Not measured")}
PHASES = {"idle": "Resting", "windows": "Four windows open", "animate": "Window animations", "drag": "Shaking a window",
          "cpu1": "CPU, one core", "cpu": "CPU, every core", "gpu": "GPU", "both": "CPU and GPU", "cool": "Cooling down"}

def system(b):
    osr = dict(l.split("=", 1) for l in (read("/etc/os-release") or "").splitlines() if "=" in l)
    cpu = next((l.split(":")[1].strip() for l in read("/proc/cpuinfo").splitlines() if l.startswith("model name")), "?")
    ac = [read(p + "/online") for p in glob.glob("/sys/class/power_supply/*") if read(p + "/type") == "Mains"]
    img = read("/usr/share/ublue-os/image-info.json")
    return {"System": osr.get("PRETTY_NAME", "?").strip('"'), "Build": (json.loads(img).get("image-tag", "") if img and img.startswith("{") else "") or osr.get("IMAGE_VERSION", osr.get("BUILD_ID", "-")).strip('"'),
            "Linux": os.uname().release, "Desktop": f"{os.environ.get('XDG_CURRENT_DESKTOP', '?')} ({os.environ.get('XDG_SESSION_TYPE', '?')})",
            "CPU": cpu, "GPU": b.gpu_name or out(["nvidia-smi", "--query-gpu=name", "--format=csv,noheader"]) or "?",
            "Memory": f"{int(read('/proc/meminfo').split()[1]) / 1048576:.1f} GB", "Power": "Charger" if "1" in ac else "Battery",
            "Power profile": read("/sys/firmware/acpi/platform_profile", "?")}

def show(v, unit=""):
    if v is None: return "–"
    return (f"{v:,.0f}" if abs(v) >= 100 else f"{v:.1f}".rstrip("0").rstrip(".")) + (" " + unit if unit else "")

def chart(cid, title, rows, series, unit, top=None, ref=None):
    """One line chart: series = [(key, name, slot)], phases marked along the bottom."""
    W, H, L, R, T, B = 920, 230, 44, 96, 12, 40
    vals = [r[k] for r in rows for k, _, _ in series if r[k] is not None]
    if not vals: return ""
    top = top or next(s for s in (50, 100, 150, 200, 500, 1000, 2000, 4000, 8000, 16000, 32000, 64000, 1e9) if s >= max(vals) * 1.05)
    n = len(rows); x = lambda i: L + (W - L - R) * i / max(n - 1, 1); y = lambda v: T + (H - T - B) * (1 - v / top)
    s = [f'<svg viewBox="0 0 {W} {H}" role="img" aria-label="{html.escape(title)}">']
    for i in range(5):
        v = top * i / 4; s.append(f'<line class="grid" x1="{L}" x2="{W - R}" y1="{y(v):.1f}" y2="{y(v):.1f}"/><text x="{L - 6}" y="{y(v) + 4:.1f}" text-anchor="end">{v:,.0f}</text>')
    i = 0; num_ = 0
    while i < n:
        j = i
        while j + 1 < n and rows[j + 1]["phase"] == rows[i]["phase"]: j += 1
        num_ = list(PHASES).index(rows[i]["phase"]) + 1
        if i: s.append(f'<line class="grid" x1="{x(i):.1f}" x2="{x(i):.1f}" y1="{T}" y2="{H - B + 6}"/>')
        s.append(f'<text x="{(x(i) + x(j)) / 2:.1f}" y="{H - B + 18}" text-anchor="middle">{num_}</text>'); i = j + 1
    if ref and ref[0] <= top:
        s.append(f'<line class="ref" x1="{L}" x2="{W - R}" y1="{y(ref[0]):.1f}" y2="{y(ref[0]):.1f}"/><text x="{W - R + 6}" y="{y(ref[0]) + 4:.1f}">{ref[1]}</text>')
    for k, _, slot in series:
        d, pen = [], False
        for i, r in enumerate(rows):
            if r[k] is None: pen = False; continue
            d.append(f'{"L" if pen else "M"}{x(i):.1f},{y(min(r[k], top)):.1f}'); pen = True
        s.append(f'<path class="s{slot}" d="{" ".join(d)}"/>')
    s.append(f'<line class="cross" y1="{T}" y2="{H - B}" x1="-9" x2="-9"/></svg>')
    legend = "" if len(series) < 2 else '<div class="legend">' + "".join(f'<span><i class="b{c}"></i>{html.escape(nm)}</span>' for _, nm, c in series) + "</div>"
    data = json.dumps({"l": L / W, "r": (W - R) / W, "w": W, "u": unit, "names": [nm for _, nm, _ in series], "slots": [c for _, _, c in series],
                       "rows": [[PHASES[r["phase"]], r["t"]] + [r[k] for k, _, _ in series] for r in rows]})
    return f'<figure id="{cid}"><figcaption>{html.escape(title)}</figcaption>{legend}<div class="plot">{"".join(s)}<div class="tip" hidden></div></div><script type="application/json">{data}</script></figure>'

CSS = """:root{color-scheme:light;--bg:#f6f6f6;--card:#fff;--ink:#191919;--soft:#666;--line:#e4e4e4;--s1:#257de0;--s2:#f47230}
@media(prefers-color-scheme:dark){:root{color-scheme:dark;--bg:#111;--card:#191919;--ink:#efefef;--soft:#9c9c9c;--line:#333;--s1:#338ced;--s2:#e76624}}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--ink);font:15px/1.5 Inter,system-ui,sans-serif}main{max-width:1000px;margin:auto;padding:32px 20px 64px}
h1{font-size:28px;margin:0}h2{font-size:19px;margin:36px 0 10px}p{margin:6px 0}.soft,small{color:var(--soft)}
.card,figure{background:var(--card);border:1px solid var(--line);border-radius:12px;padding:16px;margin:12px 0}.scroll{overflow-x:auto}
table{border-collapse:collapse;width:100%;font-variant-numeric:tabular-nums}th,td{text-align:left;padding:7px 10px;border-bottom:1px solid var(--line);vertical-align:top}th{color:var(--soft);font-weight:500}tr:last-child td{border:0}
.st{white-space:nowrap}.st b{display:inline-block;width:20px;height:20px;line-height:20px;border-radius:10px;text-align:center;font-size:12px;margin-right:7px;color:#191919}
.good b{background:#0aac23}.warn b{background:#fbb315}.over b{background:#dc3c3d;color:#fff}.none b{background:var(--line);color:var(--ink)}
figcaption{font-weight:600}.legend{display:flex;gap:16px;color:var(--soft);font-size:13px}.legend i,.tip i{display:inline-block;width:12px;height:3px;border-radius:2px;margin-right:6px;vertical-align:middle}.b1{background:var(--s1)}.b2{background:var(--s2)}
.plot{position:relative}svg{width:100%;height:auto;display:block}svg text{fill:var(--soft);font-size:12px}.grid{stroke:var(--line)}.ref{stroke:var(--soft);stroke-width:1.5;stroke-dasharray:6 4}.cross{stroke:var(--soft)}
path{fill:none;stroke-width:2;stroke-linejoin:round;stroke-linecap:round}.s1{stroke:var(--s1)}.s2{stroke:var(--s2)}
.tip{position:absolute;top:8px;pointer-events:none;background:var(--card);border:1px solid var(--line);border-radius:8px;padding:6px 10px;font-size:13px;white-space:nowrap}"""
JS = """document.querySelectorAll('figure').forEach(f=>{const d=JSON.parse(f.querySelector('script').textContent),p=f.querySelector('.plot'),t=f.querySelector('.tip'),c=f.querySelector('.cross');
p.addEventListener('pointermove',e=>{const b=p.getBoundingClientRect(),q=(e.clientX-b.left)/b.width,n=d.rows.length;let i=Math.round((q-d.l)/(d.r-d.l)*(n-1));i=Math.max(0,Math.min(n-1,i));
const r=d.rows[i],x=d.l+(d.r-d.l)*(n>1?i/(n-1):0);c.setAttribute('x1',x*d.w);c.setAttribute('x2',x*d.w);t.hidden=false;t.replaceChildren();
const h=document.createElement('div');h.textContent=r[0]+', '+Math.round(r[1])+' s';t.append(h);d.names.forEach((m,k)=>{const l=document.createElement('div'),s=document.createElement('i');s.className='b'+d.slots[k];l.append(s,m+' '+(r[k+2]==null?'–':r[k+2]+' '+d.u));t.append(l)});
if(x>.6){t.style.left='auto';t.style.right=(1-x)*100+1+'%'}else{t.style.right='auto';t.style.left=x*100+1+'%'}});
p.addEventListener('pointerleave',()=>{t.hidden=true;c.setAttribute('x1',-9);c.setAttribute('x2',-9)})});"""

def verdict(levels):
    state, text = verdict_of(levels)
    miss = sum(l["state"] == "none" for l in levels)
    return state, text + (f" {miss} more could not be measured." if miss else "")

def verdict_of(levels):
    over = [l for l in levels if l["state"] == "over"]; warn = [l for l in levels if l["state"] == "warn"]
    done = [l for l in levels if l["state"] != "none"]
    if over: return "over", f"{len(over)} of {len(done)} readings are too high or too slow. This needs work."
    if warn: return "warn", f"Nothing is far off, but {len(warn)} of {len(done)} readings are above the recommended level."
    return "good", f"All {len(done)} readings are within the recommended level."

def write_report(folder, info, P, rows, notes, old):
    e, levels = html.escape, judge(P)
    st, text = verdict(levels)
    badge = lambda s, t=None: f'<span class="st {s}"><b>{STATE[s][0]}</b>{e(t or STATE[s][1])}</span>'
    lv = "".join(f'<tr><td>{e(l["label"])}<br><small>{e(l["src"])}</small></td><td>{show(l["value"], l["unit"])}</td>'
                 f'<td>{"at least" if l["up"] else "up to"} {show(l["good"], l["unit"])}</td><td>{"under" if l["up"] else "over"} {show(l["bad"], l["unit"])}</td><td>{badge(l["state"])}</td></tr>' for l in levels)
    todo = [k for k in FIX if any(l["phase"] == k and l["state"] in ("over", "warn") for l in levels)]
    fix = "".join(f"<li><b>{PHASES[k]}:</b> {e(FIX[k])}</li>" for k in todo) or "<li>Nothing is above its recommended level.</li>"
    ph = "".join(f'<tr><td>{list(PHASES).index(k) + 1}. {PHASES[k]}</td><td>{show(d.get("cpu"), "%")}</td><td>{show(d.get("gpu"), "%")}</td><td>{show(d.get("gpu_work"), "%")}</td><td>{show(d.get("cpu_temp_max"), "°C")}</td><td>{show(d.get("gpu_temp_max"), "°C")}</td>'
                 f'<td>{show(d.get("cpu_mhz"), "MHz")}</td><td>{show(d.get("gpu_mhz"), "MHz")}</td><td>{show(d.get("cpu_w"), "W")}</td><td>{show(d.get("gpu_w"), "W")}</td><td>{show(d.get("mem"), "MB")}</td></tr>' for k, d in P.items())
    top = "".join(f'<tr><td>{PHASES[k]}</td><td>{e(", ".join(f"{n} {show(v)}%" for n, v in d["apps"]) or "–")}</td><td>{e(", ".join(f"{n} {show(v)}%" for n, v in d["gpu_apps"] if v > 0) or "–")}</td></tr>'
                  for k, d in P.items() if k in ("idle", "windows", "animate", "drag", "cool"))
    runs = [(r["info"], r["phases"], r["when"], r.get("name", "")) for r in old]
    g = lambda p, a, b: show(p.get(a, {}).get(b))
    cmp_ = "".join(f'<tr><td>{e(w)}<br><small>{e(nm or i["System"])}, {e(i["Power profile"])}</small></td><td>{g(p, "cpu1", "cpu_score")}</td><td>{g(p, "cpu", "cpu_score")}</td><td>{g(p, "gpu", "gpu_score")}</td><td>{g(p, "idle", "cpu")}%</td><td>{g(p, "idle", "gpu_work")}%</td><td>{g(p, "animate", "gpu_work")}%</td><td>{g(p, "drag", "gpu_work")}%</td><td>{g(p, "idle", "mem")} MB</td></tr>' for i, p, w, nm in runs)
    note = "".join(f"<p>{e(n)}</p>" for n in notes)
    charts = (chart("temp", "Temperature, °C", rows, [("cpu_temp", "CPU", 1), ("gpu_temp", "GPU", 2)], "°C", 120, (87, "GPU target 87"))
              + chart("load", "Use, %", rows, [("cpu", "CPU", 1), ("gpu", "GPU", 2)], "%", 100)
              + chart("work", "GPU work, % of what it can do at full speed", rows, [("gpu_work", "GPU work", 2)], "%", 100)
              + chart("mhz", "Speed, MHz", rows, [("cpu_mhz", "CPU", 1), ("gpu_mhz", "GPU", 2)], "MHz")
              + chart("watt", "Power, W", rows, [("cpu_w", "CPU", 1), ("gpu_w", "GPU", 2)], "W")
              + chart("mem", "Memory in use, MB", rows, [("mem", "Memory", 1)], "MB"))
    page = f"""<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>Airly Benchmark report</title><style>{CSS}</style></head><body><main>
<h1>Airly Benchmark</h1><p class="soft">{e(old[-1]["when"])}{(" · " + e(old[-1]["name"])) if old[-1].get("name") else ""}</p>
<div class="card"><p>{badge(st, text)}</p>{note}</div>
<h2>Recommended levels</h2><div class="card scroll"><table><tr><th>Reading</th><th>Measured</th><th>Recommended</th><th>Too much</th><th>Result</th></tr>{lv}</table></div>
<h2>What to fix</h2><div class="card"><ul>{fix}</ul></div>
<h2>Second by second</h2><p class="soft">The numbers along the bottom are the parts in the next table. Point at a chart to read it. GPU use jumps about at rest because the GPU keeps changing speed: the same small job is 5% at full speed and 40% at a slow one. GPU work corrects for that.</p>{charts}
<h2>Every part</h2><div class="card scroll"><table><tr><th>Part</th><th>CPU use</th><th>GPU use</th><th>GPU work</th><th>Hottest CPU</th><th>Hottest GPU</th><th>CPU speed</th><th>GPU speed</th><th>CPU power</th><th>GPU power</th><th>Memory</th></tr>{ph}</table></div>
<h2>Busiest programs</h2><p class="soft">CPU: 100% is one full core of {CPUS}. This tool counts too: python3 and nvidia-smi.</p><div class="card scroll"><table><tr><th>Part</th><th>CPU</th><th>GPU</th></tr>{top}</table></div>
<h2>Compared with earlier runs</h2><p class="soft">Scores only compare with this same tool. CPU: million steps a second. GPU: test pictures a second. Higher is better.</p><div class="card scroll"><table><tr><th>Run</th><th>CPU, one core</th><th>CPU, all cores</th><th>GPU</th><th>Resting CPU</th><th>Resting GPU work</th><th>Animations GPU work</th><th>Shaking GPU work</th><th>Memory</th></tr>{cmp_}</table></div>
<h2>This computer</h2><div class="card scroll"><table>{"".join(f"<tr><th>{e(k)}</th><td>{e(str(v))}</td></tr>" for k, v in info.items())}</table></div>
<p class="soft">Airly targets are our own goals for a light desktop, not official limits. This tool does not measure dropped frames.</p></main><script>{JS}</script></body></html>"""
    with open(os.path.join(folder, "report.html"), "w", encoding="utf-8") as f: f.write(page)
    lines = ["AIRLY BENCHMARK  " + old[-1]["when"], text, *notes, ""] + [f"{k}: {v}" for k, v in info.items()] + ["", "RECOMMENDED LEVELS"]
    lines += [f"  [{STATE[l['state']][1]:<17}] {l['label']}: {show(l['value'], l['unit'])}  (recommended {'at least' if l['up'] else 'up to'} {show(l['good'], l['unit'])})" for l in levels]
    lines += ["", "WHAT TO FIX"] + ([f"  {PHASES[k]}: {FIX[k]}" for k in todo] or ["  Nothing is above its recommended level."])
    with open(os.path.join(folder, "report.txt"), "w", encoding="utf-8") as f: f.write("\n".join(lines) + "\n")
    with open(os.path.join(folder, "readings.csv"), "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, rows[0].keys()); w.writeheader(); w.writerows(rows)
    return text, levels

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--quick", action="store_true", help="a one-minute trial")
    ap.add_argument("--stress-only", action="store_true", help="hardware only, no desktop part")
    ap.add_argument("--name", default="", help="a name for this run, shown in the comparison")
    ap.add_argument("--reports", default="", help="where reports go (default: next to this file)")
    ap.add_argument("--events", action="store_true", help=argparse.SUPPRESS)
    a = ap.parse_args()
    global EVENTS; EVENTS = a.events
    b = Bench(a); signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    say_("\033[1mAirly Benchmark\033[0m\nMeasures the desktop, then loads the CPU and GPU fully. Ctrl+C stops it at any time.")
    say_(f"It stops by itself if the CPU reaches {CPU_STOP} °C or the GPU {GPU_STOP} °C for 3 seconds.")
    info = system(b)
    if info["Power"] == "Battery":
        b.notes.append("Run on battery: speeds are lower than on the charger."); say_("\n  On battery. Plug in the charger for fair results.")
    try: b.run()
    except KeyboardInterrupt: say_("\nStopped. No report was written."); return 1
    info["GPU"] = b.gpu_name or info["GPU"]
    if a.quick: b.notes.append("Quick trial: too short to judge heat or speed under load.")
    P, now = b.results(), datetime.now()
    base = a.reports or os.path.join(HERE, "reports")
    try: os.makedirs(base, exist_ok=True); folder = os.path.join(base, now.strftime("%Y-%m-%d_%H-%M-%S")); os.makedirs(folder)
    except OSError:
        base = os.path.expanduser("~/Airly-Benchmark"); folder = os.path.join(base, now.strftime("%Y-%m-%d_%H-%M-%S")); os.makedirs(folder)
        say_("\nThe reports folder can't be written to, so the report goes to your home folder. Copy it before you restart.")
    me = dict(when=now.strftime("%d %b %Y, %H:%M"), name=a.name or ("Quick trial" if a.quick else ""), info=info, phases=P, notes=b.notes)
    old = []
    for f in sorted(glob.glob(os.path.join(base, "*", "results.json"))):
        try: old.append(json.load(open(f, encoding="utf-8")))
        except (OSError, ValueError): pass
    with open(os.path.join(folder, "results.json"), "w", encoding="utf-8") as f: json.dump(me, f, indent=1, ensure_ascii=False)
    text, levels = write_report(folder, info, P, b.meter.rows, b.notes, old + [me]); os.sync()
    tell("done", report=os.path.join(folder, "report.html"), folder=folder, state=verdict(levels)[0], text=text, notes=b.notes,
         levels=[dict(label=l["label"], measured=show(l["value"], l["unit"]), state=l["state"], result=STATE[l["state"]][1],
                      recommended=("at least " if l["up"] else "up to ") + show(l["good"], l["unit"])) for l in levels])
    say_(f"\n\033[1m{text}\033[0m")
    for l in levels:
        if l["state"] in ("over", "warn"): say_(f"  {STATE[l['state']][0]} {l['label']}: {show(l['value'], l['unit'])} (recommended {'at least' if l['up'] else 'up to'} {show(l['good'], l['unit'])})")
    say_("\nReport: " + os.path.join(folder, "report.html"))
    return 0
if __name__ == "__main__": sys.exit(main())
