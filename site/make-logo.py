#!/usr/bin/env python3
"""Emit logo.svg from a 16x16 bitmap. '#' = ring, '+' = head accent."""
ART = """
................
.....####.......
...##....##..#..
..#........#.#..
.#..........##..
.#.........#....
#..............#
#..............#
#..............#
#..............#
.#............#.
.#............#.
..#..........#..
...##......##...
.....######.....
................
"""
ROWS = [r for r in ART.strip("\n").splitlines()]
W = max(len(r) for r in ROWS)
H = len(ROWS)
CELL = 8
def path():
    d = []
    for y, row in enumerate(ROWS):
        for x, ch in enumerate(row):
            if ch == "#":
                d.append(f"M{x*CELL} {y*CELL}h{CELL}v{CELL}h-{CELL}z")
    return "".join(d)
svg = (
    f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W*CELL} {H*CELL}" '
    f'width="{W*CELL}" height="{H*CELL}" role="img" aria-label="ouro">'
    f'<path fill="#7aa2ff" shape-rendering="crispEdges" d="{path()}"/></svg>\n'
)
open("logo.svg", "w").write(svg)
print(f"logo.svg {W}x{H} cells, {len(svg)} bytes")
