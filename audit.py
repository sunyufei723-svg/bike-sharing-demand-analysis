"""Run the supplied SQL audits against an in-memory copy of the CSV."""
from pathlib import Path
import csv
import json
import re
import sqlite3

ROOT = Path(__file__).resolve().parent

def main():
    with (ROOT / 'bike_regression.csv').open(encoding='utf-8-sig', newline='') as handle:
        reader = csv.DictReader(handle)
        fields = reader.fieldnames
        rows = list(reader)
    if not fields or any(not re.fullmatch(r'[a-z_]+', c) for c in fields):
        raise ValueError('Unexpected input schema')
    with sqlite3.connect(':memory:') as database:
        definitions = ','.join('"' + c + '" ' + ('TEXT' if c == 'date' else 'NUMERIC') for c in fields)
        database.execute('CREATE TABLE rentals (' + definitions + ')')
        database.executemany('INSERT INTO rentals VALUES (' + ','.join('?' for _ in fields) + ')',
                             ([row[c] for c in fields] for row in rows))
        results = {}
        parts = re.split(r'-- name: ([a-z_]+)\n', (ROOT / 'audit.sql').read_text(encoding='utf-8'))
        for index in range(1, len(parts), 2):
            name, query = parts[index], parts[index + 1].strip()
            cursor = database.execute(query)
            columns = [description[0] for description in cursor.description]
            results[name] = [dict(zip(columns, row)) for row in cursor.fetchall()]
        coverage = results['sample_coverage'][0]
        assert coverage['observed_hours'] == 17379
        assert coverage['observed_days'] == 731
        assert coverage['absent_hour_slots'] == 165
        assert not results['duplicate_keys']
        split = {item['split']: item['observations'] for item in results['temporal_split']}
        assert split == {'train': 15211, 'test': 2168}
    print(json.dumps({'status': 'passed', 'audits': results}, ensure_ascii=False, indent=2))

if __name__ == '__main__':
    main()
