# Finds flicker: a frame that differs from both neighbours while they agree, and jumps far bigger than those around them.
import sys, numpy as np
from pathlib import Path
from PIL import Image
for d in sorted(p for p in Path(sys.argv[1]).glob('*/*') if p.is_dir()):
    files = sorted(d.glob('*.png'))
    if len(files) < 3: print(d, 'too few frames', len(files)); continue
    f = [np.asarray(Image.open(p)).astype(np.int16) for p in files]
    log = (d / 'log.txt').read_text().splitlines()
    ms = [int(l.split()[0]) for l in log]
    step = [0] + [float(np.abs(f[i] - f[i-1]).mean()) for i in range(1, len(f))]
    blip = [i for i in range(1, len(f)-1) if (np.minimum(np.abs(f[i]-f[i-1]).max(2), np.abs(f[i]-f[i+1]).max(2)) > 24).mean() > .01 and (np.abs(f[i-1]-f[i+1]).max(2) > 24).mean() < .3*(np.minimum(np.abs(f[i]-f[i-1]).max(2), np.abs(f[i]-f[i+1]).max(2)) > 24).mean()]
    mid = [f[i][f[i].shape[0]//2-20:f[i].shape[0]//2+20, f[i].shape[1]//2+40:f[i].shape[1]//2+90].mean() for i in range(len(f))]
    print(f"== {d}: {len(f)} frames, blips {blip}")
    print('   ms/step/middle: ' + ' '.join(f"{ms[i]}:{step[i]:.1f}:{mid[i]:.0f}" for i in range(len(f)) if step[i] > .05))
    act = [i for i in range(len(f)) if step[i] > .3] or [0]
    a, b = max(0, act[0]-1), min(len(f)-1, act[-1]+1)
    pick = [round(a + (b-a)*k/19) for k in range(20)] if b-a > 19 else range(a, b+1)
    w, h = Image.open(files[0]).size; w, h = w//2, h//2
    sheet = Image.new('RGB', (w*4, h*5))
    for k, i in enumerate(pick): sheet.paste(Image.open(files[i]).resize((w, h)), (k % 4*w, k//4*h))
    sheet.save(f"{sys.argv[1]}/sheet-{d.parent.name}-{d.name}.jpg", quality=82)
    print('   sheet:', [ms[i] for i in pick])

for t in Path(sys.argv[1]).glob('*/launchpad.txt'): print(t.read_text())
