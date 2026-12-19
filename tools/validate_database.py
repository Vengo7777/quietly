"""Independent checks of the exported assets and SQLite snapshot."""
import collections,json,pathlib,re,sqlite3
root=pathlib.Path(__file__).resolve().parents[1]
places=json.loads((root/'assets/data/places.json').read_text());metro=json.loads((root/'assets/data/metro.json').read_text());ring=json.loads((root/'data_sources/mkad.geojson').read_text())['features'][0]['geometry']['coordinates'][0]
def contains(lat,lon):
 crosses=0
 for (x1,y1),(x2,y2) in zip(ring,ring[1:]+ring[:1]):
  if (y1>lat)!=(y2>lat) and lon<(x2-x1)*(lat-y1)/(y2-y1)+x1:crosses+=1
 return crosses%2==1
stations=metro['stations'];assert len(stations)==240
assert contains(55.76,37.62)
assert not contains(55.745113,37.864052) # Novokosino, outside MKAD
assert not contains(55.5378,37.5158) # Butovo, outside MKAD
assert all(contains(p['lat'],p['lon']) for p in stations)
assert len({(p['name'],p['line']) for p in stations})==len(stations)
assert not any(p['line']=='Некрасовская' and p['name'] in ['Авиамоторная','Лефортово','Электрозаводская'] for p in stations)
assert not any('Каховская линия'==p['line'] or p['line'].startswith('МЦ') for p in stations)
for required in ['ЗИЛ','Крымская','Вавиловская','Звенигородская','Бульвар Генерала Карбышева','Китай-город','Лесопарковая']:
 assert any(p['name']==required for p in stations),required
records=places['places'];assert len(records)==places['meta']['total_places']
assert dict(collections.Counter(p['category'] for p in records))==places['meta']['categories']
assert len({p['id'] for p in records})==len(records)
assert not any(re.search('drinkit|дринкит|french coffee|френч кофе|cofix|кофикс',p['name'],re.I) for p in records)
for p in records:
 assert 55.3 < p['lat'] < 56.0 and 37.2 < p['lon'] < 38
 assert p['sources'] and p['address']
 if not p['id'].startswith('msk-'):
  assert p['coordinate_status']!='editorial_approximate'
  assert p['address'] not in ['г. Москва','Москва']
  assert p['checked_at']=='2026-12-18'
for p in records:
 if p['category']=='embankment':
  assert len(p['route_waypoints'])>=2 and p['waterfront']
  assert all(contains(*point) for point in p['route_waypoints'])
  src=next(x for x in json.loads((root/'data_sources/embankments.json').read_text()) if x['id']==p['id'])
  assert src['osm_tags'].get('highway') in ['footway','pedestrian','service']
  assert src['osm_tags'].get('foot')!='no' and src['osm_tags'].get('access') not in ['no','private']
greens=[p for p in records if p['id'].startswith('green-')]
assert len(greens)>=800
assert all(contains(p['lat'],p['lon']) for p in greens)
assert not any(re.search('газон|объект озеленения|территор.+школ|дошкольн',p['name'],re.I) for p in greens)
assert len([p for p in records if p['id'].startswith('coffee-')])>=37
assert sum(p['category']=='cafe' and p.get('brand')!='Surf Coffee' for p in records)>=60
park=next(p for p in records if p['id']=='msk-029')
assert len(park['route_waypoints'])>=2 and park['coordinate_status']=='osm_walkway'
con=sqlite3.connect(root/'database/moscow_quiet_route.sqlite')
assert con.execute('PRAGMA integrity_check').fetchone()[0]=='ok'
assert con.execute('PRAGMA foreign_key_check').fetchall()==[]
assert con.execute('SELECT count(*) FROM places').fetchone()[0]==len(records)
assert con.execute('SELECT count(*) FROM stations').fetchone()[0]==len(stations)
for id,raw in con.execute('SELECT id,record_json FROM places'):
 assert json.loads(raw)==next(p for p in records if p['id']==id)
print(f'Validated {len(records)} places, {len(stations)} station points, exclusions, source fields, river waypoints and SQLite parity.')
