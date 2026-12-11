"""Validate source conversion boundaries without requests to external services."""
from pathlib import Path
import importlib.util
import json
import unittest

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('food_import', ROOT / 'scripts/import-food-catalog.py')
catalog = importlib.util.module_from_spec(spec)
spec.loader.exec_module(catalog)


class FoodCatalogImportTests(unittest.TestCase):
    def product(self):
        return {'code': '0123456789012', 'product_name': 'Продукт', 'brands': '', 'quantity': '250 г',
                'energy-kcal_100g': '200', 'proteins_100g': '10', 'fat_100g': '8', 'carbohydrates_100g': '22'}

    def test_missing_values_are_never_invented(self):
        for field in ['energy-kcal_100g', 'proteins_100g', 'fat_100g', 'carbohydrates_100g']:
            row = self.product()
            del row[field]
            with self.assertRaises(ValueError):
                catalog.off_record(row)

    def test_explicit_units_keep_mass_and_volume_distinct(self):
        for text, unit in [('6 x 100 г', 'grams'), ('0,5 кг', 'grams'), ('1.5 l', 'milliliters'), ('200мл', 'milliliters')]:
            self.assertEqual(catalog.off_unit(text), unit)
        for text in ['', '1 pack', '100 г + 200 мл']:
            with self.assertRaises(ValueError):
                catalog.off_unit(text)
        row = self.product()
        row.update(quantity='100 ml', **{'energy-kcal_100g': '500', 'carbohydrates_100g': '125'})
        self.assertEqual(catalog.off_record(row)['product']['unit'], 'milliliters')
        row['quantity'] = '100 g'
        with self.assertRaises(ValueError):
            catalog.off_record(row)

    def test_kilojoules_convert_and_barcode_stays_text(self):
        row = self.product()
        row['energy-kcal_100g'] = ''
        row['energy_100g'] = '836.8'
        product = catalog.off_record(row)['product']
        self.assertAlmostEqual(product['per100Units']['calories'], 200)
        self.assertEqual(product['barcode'], '0123456789012')

    def test_source_entities_do_not_leak_into_display_names(self):
        row = self.product()
        row['product_name'] = 'Йогурт &quot;Натуральный&quot;'
        self.assertEqual(catalog.off_record(row)['product']['name'], 'Йогурт "Натуральный"')

    def test_provenance_and_reproducibility(self):
        generated = catalog.generate()
        self.assertEqual((ROOT / 'Resources/FoodCatalog/catalog.json').read_bytes(), generated)
        values = json.loads(generated)
        self.assertEqual(values['license'], 'ODbL-1.0')
        self.assertTrue(all('imageURL' not in row['product'] for row in values['records']))
        import yaml
        project = yaml.safe_load((ROOT / 'project.yml').read_text())
        resource = {'path': 'Resources/FoodCatalog', 'type': 'folder', 'buildPhase': 'resources'}
        self.assertIn(resource, project['targets']['FitLife']['sources'])
        for target in ['FitLifeWatch', 'FitLifeWidgets']:
            self.assertNotIn(resource, project['targets'][target]['sources'])


if __name__ == '__main__':
    unittest.main()
