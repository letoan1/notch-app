"""Extract only the notch from the existing guide source. Run from design/promo."""
from pathlib import Path
import subprocess

base = Path("public/guide-panels")
# Source seconds, duration, x, width, height, private rectangles in source coordinates.
shots = {
    "rest": (2.2, .04, 1426, 560, 70, [(1425,0,575,74)]),
    "allow": (37.46, 2.72, 1115, 1180, 376, []),
    "choice": (45.0, 3.24, 1115, 1180, 516, []),
    "build": (88.6, 3.5, 1317, 776, 210, []),
    "passed": (94.0, 1.9, 1317, 776, 210, []),
    "limits": (13.9, 2.37, 1115, 1180, 373, []),
    "mac": (10.08, 1.14, 1115, 1180, 373, []),
    "files": (158.75, 1.8, 1115, 1180, 376, [(1144,275,395,58)]),
    "music": (190.02, 1.16, 1115, 1180, 372, [(1138,93,508,131),(1140,195,237,147)]),
    "pixel": (195.05, .04, 1111, 1190, 385, [(1143,96,505,114),(1146,187,231,145)]),
    "cassette": (200.05, .04, 1116, 1176, 388, [(1140,147,491,57)]),
    "beret": (202.82, .04, 1115, 1180, 380, [(1139,111,509,137),(1140,211,234,142)]),
}
for name, (start, duration, x, width, height, masks) in shots.items():
    dest = base / name
    dest.mkdir(parents=True, exist_ok=True)
    filters = [f'drawbox=x={a}:y={b}:w={c}:h={d}:color=black:t=fill' for a,b,c,d in masks]
    filters.extend([f'crop={width}:{height}:{x}:0','fps=30'])
    subprocess.run(['ffmpeg','-loglevel','error','-y','-ss',str(start),'-i','public/guide-src.mp4','-t',str(duration),'-vf',','.join(filters),'-q:v','2',str(dest/'%03d.jpg')],check=True)
