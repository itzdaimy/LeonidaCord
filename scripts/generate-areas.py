import argparse
import json
import struct
import xml.etree.ElementTree as xml
from pathlib import Path

LAYERS = {
    'map_regions': 'Neighborhood',
    'map_regions_50_neighborhoods': 'Neighborhood',
    'map_regions_90_subneighborhoods': 'Neighborhood',
    'map_regions_40_city_town_rural': 'City',
    'map_regions_20_counties': 'County',
    'map_regions_97_water': 'Water',
}
VIRTUAL_BASE = 0x50000000
TEXT_PAGE = 0x100000
FIRST_PAGE = 4


def read_text(path):
    data = path.read_bytes()
    count = struct.unpack_from('<I', data, 0x48)[0]
    table = struct.unpack_from('<Q', data, 0x38)[0] - VIRTUAL_BASE
    regions = {}
    for index in range(count):
        kind, size, address = struct.unpack_from('<IIQ', data, table + index * 16)
        regions[kind] = address - VIRTUAL_BASE, size
    strings, _ = regions[0x10]
    values, _ = regions[0xA8478889]
    labels, label_bytes = regions[0x101]

    text = {}
    for offset in range(labels, labels + label_bytes, 16):
        label, reserved, value = struct.unpack_from('<IIQ', data, offset)
        if reserved or value & 0xFFFFFF != 1:
            continue
        location = struct.unpack_from('<Q', data, values + (value >> 24) * 16 + 8)[0]
        page = (location & 0xFFFFF) - FIRST_PAGE
        if page not in (0, 1):
            continue
        start = strings + page * TEXT_PAGE + (location >> 20)
        text[label] = data[start:data.index(0, start)].decode('utf-8', 'replace')
    return text


def size(points):
    return abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(points, points[1:] + points[:1]))) / 2


def prefix(name, kind):
    last = name.split()[-1]
    if kind == 'Water':
        article = last in ('River', 'Ocean', 'Canal', 'Straits') or name.startswith('Gulf ')
        return 'on the' if article else 'on'
    if last in ('Islands', 'Keys', 'District') or name == 'Stockyard':
        return 'in the'
    if name == 'Sandbars':
        return 'at the'
    if last in ('Island', 'Key'):
        return 'on'
    if last in ('Station', 'Links', 'Point', 'VCIA') or name == 'Port Vice City':
        return 'at'
    return 'in'


def read_areas(folder, text):
    for layer, kind in LAYERS.items():
        path = next(folder.glob(f'*{layer}_all*.xml'))
        for node in xml.parse(path).getroot().find('Nodes'):
            label = next(filter(None, (item.findtext('LocName') for item in node.findall('Components/Item'))), None)
            if not label:
                continue
            name = text[int(label.removeprefix('hash_'), 16)]
            points = []
            for vertex in node.find('Shape/Verts'):
                point = round(float(vertex.get('x'))), round(float(vertex.get('y')))
                if not points or point != points[-1]:
                    points.append(point)
            yield kind, size(points), name, points


def main():
    parser = argparse.ArgumentParser(description='Build src/area_data.h from GTA VI map regions exported with RPFViewer.')
    parser.add_argument('regions', type=Path, help='folder with the map_regions*/all files exported as XML')
    parser.add_argument('text', type=Path, help='the global file extracted from american_final.rpf')
    parser.add_argument('output', type=Path)
    options = parser.parse_args()

    kinds = list(dict.fromkeys(LAYERS.values()))
    areas = sorted(read_areas(options.regions, read_text(options.text)),
                   key=lambda area: (kinds.index(area[0]), area[1]))
    points = []
    rows = []
    for kind, _, name, shape in areas:
        rows.append(f'    {{{json.dumps(name)}, "{prefix(name, kind)}", AreaKind::{kind}, {len(points)}, {len(shape)}}},')
        points += shape
    lines = [', '.join(f'{{{x}, {y}}}' for x, y in points[index:index + 8]) for index in range(0, len(points), 8)]
    header = ['#pragma once', '', '#include "areas.h"', '', 'namespace leonidacord {', '',
              'inline constexpr AreaPoint areaPoints[] = {', *(f'    {line},' for line in lines), '};', '',
              'inline constexpr AreaShape areaShapes[] = {', *rows, '};', '', '}', '']
    options.output.write_text('\n'.join(header), encoding='utf-8', newline='\n')
    print(f'{len(areas)} areas, {len(points)} points')


if __name__ == '__main__':
    main()
