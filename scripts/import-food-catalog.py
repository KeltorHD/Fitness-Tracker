#!/usr/bin/env python3
"""Prepare pinned source extracts, then generate the bundled catalog without network access.

Download official archives explicitly; pass --usda-archive and --off-archive to
replace the extracts. Ordinary generation and --verify need only tracked files.
"""
from pathlib import Path
import argparse
import csv
import gzip
import hashlib
import html
import io
import json
import math
import re
import zipfile

ROOT = Path(__file__).resolve().parent.parent
VENDOR = ROOT / 'ThirdParty/FoodCatalog'
RESOURCE = ROOT / 'Resources/FoodCatalog'
SELECTION = ROOT / 'Data/FoodCatalog/usda-selection.tsv'
VERSION = '2026-12-11'
USDA_URL = 'https://fdc.nal.usda.gov/fdc-datasets/FoodData_Central_sr_legacy_food_csv_2018-04.zip'
OFF_URL = 'https://static.openfoodfacts.org/data/en.openfoodfacts.org.products.csv.gz'
LICENSES = {
    'USDA': {'license': 'CC0-1.0', 'url': 'https://fdc.nal.usda.gov/api-guide/'},
    'Open Food Facts': {'license': 'ODbL-1.0', 'url': 'https://opendatacommons.org/licenses/odbl/1-0/'},
}


def encoded(value):
    return (json.dumps(value, ensure_ascii=False, sort_keys=True, indent=2, allow_nan=False) + '\n').encode()


def digest(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def selection():
    with SELECTION.open() as stream:
        rows = list(csv.DictReader(stream, delimiter='\t'))
    assert len({r['fdc_id'] for r in rows}) == len(rows), 'Duplicate USDA selection'
    assert all(r['name_ru'].strip() for r in rows)
    return {r['fdc_id']: r for r in rows}


def number(value):
    try:
        result = float(value)
    except (ValueError, TypeError):
        raise ValueError('Missing nutrient') from None
    if not math.isfinite(result) or result < 0:
        raise ValueError('Invalid nutrient')
    return result


def nutrients(calories, protein, fat, carbs, unit):
    values = list(map(number, [calories, protein, fat, carbs]))
    mass = 100 if unit == 'grams' else 1000
    if values[0] > mass * 10 or any(v > mass for v in values[1:]) or sum(values[1:]) > mass * 1.05:
        raise ValueError('Implausible nutrition')
    return dict(zip(['calories', 'protein', 'fat', 'carbohydrates'], values))


def off_unit(quantity):
    # Keep only explicit, unambiguous packaging units; never assume g == ml.
    units = re.findall(r'\d+(?:[.,]\d+)?\s*(кг|kg|мл|ml|г|g|л|l)\b', quantity.lower())
    bases = {'milliliters' if u in {'мл', 'ml', 'л', 'l'} else 'grams' for u in units}
    if len(bases) != 1:
        raise ValueError('Unknown or mixed quantity basis')
    return bases.pop()


def off_record(row):
    code = row['code']
    name = html.unescape(row['product_name']).strip()
    brand = html.unescape(row.get('brands', '')).strip()
    if not re.fullmatch(r'[0-9]{8,14}', code) or not name or len(name) > 300 or len(brand) > 300:
        raise ValueError('Invalid product')
    unit = off_unit(row.get('quantity', ''))
    energy = row.get('energy-kcal_100g')
    if energy in (None, ''):
        energy = number(row.get('energy-kj_100g') or row.get('energy_100g')) / 4.184
    values = nutrients(energy, row.get('proteins_100g'), row.get('fat_100g'), row.get('carbohydrates_100g'), unit)
    return {'product': {'id': 'off:' + code, 'barcode': code, 'name': name, 'brand': brand,
                        'unit': unit, 'per100Units': values,
                        'sourceURL': 'https://world.openfoodfacts.org/product/' + code},
            'nameEN': name, 'aliases': []}


def extract_usda(archive, chosen):
    with zipfile.ZipFile(archive) as source:
        def table(name):
            path = next(p for p in source.namelist() if p.endswith('/' + name))
            return csv.DictReader(io.TextIOWrapper(source.open(path), encoding='utf-8-sig'))
        foods = {r['fdc_id']: r for r in table('food.csv') if r['fdc_id'] in chosen}
        assert foods.keys() == chosen.keys(), 'USDA selection missing from archive'
        for food in foods.values():
            food['nutrients'] = {}
        for row in table('food_nutrient.csv'):
            if row['fdc_id'] in foods and row['nutrient_id'] in {'1003', '1004', '1005', '1008'}:
                foods[row['fdc_id']]['nutrients'][row['nutrient_id']] = row['amount']
    return sorted(foods.values(), key=lambda r: int(r['fdc_id']))


def extract_off(archive):
    csv.field_size_limit(16_000_000)
    fields = ['code', 'product_name', 'brands', 'quantity', 'last_modified_t',
              'energy-kcal_100g', 'energy-kj_100g', 'energy_100g',
              'proteins_100g', 'fat_100g', 'carbohydrates_100g']
    products = {}
    scanned = 0
    with gzip.open(archive, 'rt', encoding='utf-8-sig', newline='') as stream:
        for row in csv.DictReader(stream, delimiter='\t'):
            scanned += 1
            if 'en:russia' not in row.get('countries_tags', '').split(','):
                continue
            if not re.search('[А-Яа-яЁё]', row.get('product_name', '')):
                continue
            if row.get('no_nutrition_data') == 'on' or row.get('data_quality_errors_tags'):
                continue
            selected = {f: row.get(f, '') for f in fields}
            try:
                off_record(selected)
            except ValueError:
                continue
            old = products.get(selected['code'])
            if old is None or int(selected['last_modified_t'] or 0) > int(old['last_modified_t'] or 0):
                products[selected['code']] = selected
    assert products, 'No suitable OFF records'
    return sorted(products.values(), key=lambda r: r['code']), scanned


def generate():
    chosen = selection()
    manifest = json.loads((VENDOR / 'manifest.json').read_text())
    for source in manifest['sources']:
        path = VENDOR / source['extract']
        assert digest(path) == source['extractSHA256'], f'Changed source extract: {path}'
    records = []
    for row in json.loads((VENDOR / 'usda.selected.json').read_text()):
        selected = chosen[row['fdc_id']]
        n = row['nutrients']
        values = nutrients(n['1008'], n['1003'], n['1004'], n['1005'], 'grams')
        records.append({'product': {'id': 'usda:' + row['fdc_id'], 'name': selected['name_ru'],
                                   'brand': '', 'unit': 'grams', 'per100Units': values,
                                   'sourceURL': 'https://fdc.nal.usda.gov/food-details/' + row['fdc_id'] + '/nutrients'},
                        'nameEN': row['description'], 'aliases': selected['aliases'].split(';')})
    assert len(records) == len(chosen)
    records += [off_record(r) for r in json.loads((VENDOR / 'off.selected.json').read_text())]
    assert len({r['product']['id'] for r in records}) == len(records)
    return encoded({'schemaVersion': 1, 'version': VERSION, 'sources': LICENSES,
                    'license': 'ODbL-1.0', 'licenseURL': LICENSES['Open Food Facts']['url'],
                    'records': sorted(records, key=lambda r: r['product']['id'])})


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--usda-archive', type=Path)
    parser.add_argument('--off-archive', type=Path)
    parser.add_argument('--verify', action='store_true')
    args = parser.parse_args()
    assert bool(args.usda_archive) == bool(args.off_archive), 'Supply both official source archives'
    if args.usda_archive:
        assert not args.verify
        VENDOR.mkdir(parents=True, exist_ok=True)
        usda = extract_usda(args.usda_archive, selection())
        off, scanned = extract_off(args.off_archive)
        sources = []
        for name, archive, url, filename, data in [
            ('USDA SR Legacy 2018-04', args.usda_archive, USDA_URL, 'usda.selected.json', usda),
            ('Open Food Facts CSV', args.off_archive, OFF_URL, 'off.selected.json', off),
        ]:
            path = VENDOR / filename
            path.write_bytes(encoded(data))
            sources.append({'name': name, 'url': url, 'archiveSHA256': digest(archive),
                            'extract': filename, 'extractSHA256': digest(path), 'count': len(data)})
        (VENDOR / 'manifest.json').write_bytes(encoded({'version': VERSION, 'sources': sources,
            'offRowsScanned': scanned,
            'selection': 'USDA selection.tsv; OFF sold in Russia, Cyrillic name, explicit g/ml packaging units, complete valid KBJU, no reported nutrition-data errors; no images or contributor metadata.'}))
    result = generate()
    output = RESOURCE / 'catalog.json'
    if args.verify:
        assert output.read_bytes() == result, 'Regenerate catalog: python3 scripts/import-food-catalog.py'
    else:
        RESOURCE.mkdir(parents=True, exist_ok=True)
        output.write_bytes(result)
    print(f'Food catalog: {len(json.loads(result)["records"])} products, {len(result):,} bytes; reproducible offline generation OK.')


if __name__ == '__main__':
    main()
