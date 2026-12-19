"""One-off, cached public-source collection. Nominatim requests are serial, <=1/s."""
import json,re,time,urllib.request,urllib.parse,pathlib
ROOT=pathlib.Path(__file__).resolve().parents[1];DEST=ROOT/'data_sources';DEST.mkdir(exist_ok=True)
def get(url):
 return urllib.request.urlopen(urllib.request.Request(url,headers={'User-Agent':'MoscowQuietRoutePrototype/0.3 (local non-commercial research)'}),timeout=25).read()
def save(n,j): (DEST/n).write_text(json.dumps(j,ensure_ascii=False,indent=2))
s=pathlib.Path('/tmp/quiet-surf-text').read_text();rows=[]
for c in re.split(r'Surf Coffee®\s*[×x]',s)[1:]:
 name=re.split(r'м\.|МЦК|Муравская|г\.|посёлок',c)[0].strip()
 m=re.search(r'/\s*(.*?)(?:\b(?:пн|вс|сб|пт|чт)[\s\-/]|График)',c,re.I)
 if m:
  address=re.sub(r'\s+',' ',m.group(1).strip());row={'name':'Surf Coffee × '+name,'address':'Москва, '+address,'source':'https://www.surfcoffee.ru/opening_hours'}
  if row not in rows and len(name)<30 and not re.search('Балашиха|Митино|посёлок|Московск|Солнцево',address):rows.append(row)
save('surf_official_addresses.json',rows);print('official Surf addresses',len(rows),flush=True)
cachefile=DEST/'geocoding.json';cache=json.loads(cachefile.read_text()) if cachefile.exists() else {}
# Skip incomplete mall-only addresses; never invent their street or building.
for row in rows:
 q=row['address']
 if q in cache:continue
 if not re.search(r'\d',q) or re.search('ТЦ|ТРЦ|ТЦ ',q):cache[q]=[];continue
 try:
  url='https://nominatim.openstreetmap.org/search?'+urllib.parse.urlencode({'q':q,'format':'jsonv2','limit':1,'addressdetails':1,'viewbox':'37.32,55.94,37.88,55.54','bounded':1})
  cache[q]=json.loads(get(url));save('geocoding.json',cache)
  print(len(cache),q,'=>',[(x.get('lat'),x.get('lon'),x.get('addresstype')) for x in cache[q]],flush=True)
 except Exception as e:print('retry later',q,str(e),flush=True)
 time.sleep(1.1)
save('geocoding.json',cache)
