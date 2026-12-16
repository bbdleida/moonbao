# Bao range read benchmark

Run `moon build --target native` and `node tests/oracle/benchmark.mjs` with Bao 0.13.1 on PATH. CI runs the smaller `--quick` case and records the runner and results in its log. The fixed test range is 64 KiB at the file midpoint plus 17 bytes. Each proof is decoded and compared with the original range after timing.

Windows x64, build 10.0.26300, Ryzen 9 8945HX, Node 24.24.0 and Moon 0.1.20261207, native debug build. Each timing is one CLI invocation, including startup and file I/O.

| Source MiB | Full verify ms | Full encoded bytes | Extract ms | Source bytes read | Reads | Retained proof bytes | Largest read bytes |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 219 | 1114056 | 106 | 71240 | 139 | 71240 | 1024 |
| 16 | 767 | 17825736 | 41 | 71496 | 143 | 71496 | 1024 |
| 64 | 2488 | 71303112 | 39 | 71624 | 145 | 71624 | 1024 |

Retained proof bytes are the peak logical contents of the extraction buffer. The largest read is the peak size of one record temporarily held by the extractor. Allocator capacity, traversal state and OS cache are outside these counters. The full-file CLI buffers its input and verified output, so its timings include those copies. Library callers can provide streaming read and sink callbacks for whole-file verification.

CI checks an 80 KiB read budget for this 64 KiB range and a one-chunk maximum source record. Timings are reported for reproduction and vary with host and build.
