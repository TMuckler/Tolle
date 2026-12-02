#!/usr/bin/env python3
"""Generate the complete macOS AppIcon set using macOS's built-in sips tool.

Usage: python3 Scripts/generate-app-icon.py [path/to/new-1024px-art.png]
With no argument, uses Artwork/Tolle-AppIcon-1024.png.
The input art is never modified. No Pillow or other package is required.
"""
import json
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
SOURCE = Path(sys.argv[1]).expanduser().resolve() if len(sys.argv) > 1 else ROOT / 'Artwork/Tolle-AppIcon-1024.png'
DESTINATION = ROOT / 'Tolle/Resources/Assets.xcassets/AppIcon.appiconset'


def main():
    if not SOURCE.is_file():
        raise SystemExit(f'Icon source not found: {SOURCE}')
    info = subprocess.check_output(['sips', '-g', 'pixelWidth', '-g', 'pixelHeight', str(SOURCE)], text=True)
    dimensions = dict(line.strip().split(': ', 1) for line in info.splitlines() if ': ' in line)
    if dimensions.get('pixelWidth') != '1024' or dimensions.get('pixelHeight') != '1024':
        raise SystemExit('Provide a 1024 × 1024 pixel source image.')

    # Render into a staging directory before replacing the catalog contents.
    with tempfile.TemporaryDirectory(prefix='tolle-icons-') as temporary:
        staging = Path(temporary)
        images = []
        for points in (16, 32, 128, 256, 512):
            for scale in (1, 2):
                pixels = points * scale
                filename = f'icon_{points}x{points}@{scale}x.png'
                subprocess.run(['sips', '-z', str(pixels), str(pixels), str(SOURCE), '--out', str(staging / filename)], check=True, stdout=subprocess.DEVNULL)
                images.append({'idiom': 'mac', 'size': f'{points}x{points}', 'scale': f'{scale}x', 'filename': filename})
        (staging / 'Contents.json').write_text(json.dumps({'images': images, 'info': {'author': 'xcode', 'version': 1}}, indent=2) + '\n')
        DESTINATION.mkdir(parents=True, exist_ok=True)
        for existing in DESTINATION.iterdir():
            if existing.is_file() and (existing.suffix.lower() == '.png' or existing.name == 'Contents.json'):
                existing.unlink()
        for generated in staging.iterdir():
            (DESTINATION / generated.name).write_bytes(generated.read_bytes())
    print(f'Generated {len(images)} macOS icon slots in {DESTINATION.relative_to(ROOT)}')


if __name__ == '__main__':
    main()
