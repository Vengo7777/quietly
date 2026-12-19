"""Extract public factual registry fields from the Moscower borough listings.
Listings reference Moscow open-data registry 1465; do not copy articles/photos.
"""
import pathlib,re,json,html
ROOT=pathlib.Path(__file__).resolve().parents[1];RAW=ROOT/'data_sources/neighborhood_parks_raw'
p=pathlib.Path('/tmp/v4-moscowaer')
if p.exists():(RAW/'cao.html').write_bytes(p.read_bytes())
rows=[]
for file in sorted(RAW.glob('*.html')):
 s=file.read_text();url='https://moscowaer.ru/gid/parki-i-progulki/'+file.stem
 for item in re.findall(r'<li[^>]*>(.*?)</li>',s,re.S):
  m=re.search(r'<b>🌳\s*(.*?)</b>\s*—\s*(.*?)<a\s+href="https://yandex.ru/maps/\?pt=([\d.]+),([\d.]+)',item,re.S)
  if not m:continue
  name,addr,lon,lat=m.groups();clean=lambda v:re.sub(r'\s+',' ',html.unescape(re.sub('<[^>]+>','',v))).strip()
  name=clean(name);addr=clean(addr);addr=re.sub(r'\. (?:вода|детская площадка|спортплощадка|водоём).*$','',addr).rstrip('. ')
  if not name or not addr:continue
  rows.append({'name':name,'address':'Москва, '+addr,'lat':float(lat),'lon':float(lon),'source':url,'upstream':'https://data.mos.ru/opendata/1465','category':'garden' if 'сад' in name.lower() and 'посад' not in name.lower() else 'park'})
(ROOT/'data_sources/neighborhood_parks.json').write_text(json.dumps(rows,ensure_ascii=False,indent=2));print('Extracted',len(rows),'public green-space records from',len(list(RAW.glob('*.html'))),'borough lists')
print('Dubki',[r for r in rows if 'Дубки' in r['name']])
