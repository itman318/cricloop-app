# Taps something on the emulator by its words, as a screen reader would find it. "see" only looks for it.
import re, subprocess, sys, time
sh = lambda *a: subprocess.run(['adb', 'shell', *a], capture_output=True, text=True).stdout
for _ in range(int(sys.argv[3]) if len(sys.argv) > 3 else 4):
    sh('uiautomator', 'dump', '/sdcard/u.xml'); x = sh('cat', '/sdcard/u.xml')
    hits = [m for m in re.finditer(r'<node [^>]*>', x) if sys.argv[2] in m[0] and re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', m[0])]
    if hits and sys.argv[1] == 'see': print('there:', sys.argv[2]); sys.exit(0)
    if hits:
        b = [int(v) for v in re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', hits[-1][0]).groups()]
        sh('input', 'tap', str((b[0] + b[2]) // 2), str((b[1] + b[3]) // 2)); print('tapped', sys.argv[2], b); sys.exit(0)
    time.sleep(2)
print('not found:', sys.argv[2], re.findall(r'(?:content-desc|text|hint)="([^"]+)"', x)[:20]); sys.exit(1)
