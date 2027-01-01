# Says whether a raw picture of the screen has red or gold at the left edge of the score, and keeps it as a PNG.
import struct, sys, zlib
d = open('m.raw', 'rb').read()
w, h = struct.unpack('<II', d[:8])
o = len(d) - w * h * 4
if d[o + (700 * w + 30) * 4] <= 150: sys.exit(1)
rows = b''.join(b'\0' + d[o + y * w * 4:o + (y + 1) * w * 4] for y in range(h))
part = lambda k, b: struct.pack('>I', len(b)) + k + b + struct.pack('>I', zlib.crc32(k + b))
open(sys.argv[1], 'wb').write(b'\x89PNG\r\n\x1a\n' + part(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0)) + part(b'IDAT', zlib.compress(rows, 3)) + part(b'IEND', b''))
