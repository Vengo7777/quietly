"""Rebuild the versioned app assets and SQLite snapshot from cached public facts.
No network calls. Rejected/incomplete address matches stay in the research queue.
"""
import collections,hashlib,json,pathlib,re,sqlite3,math,difflib
ROOT=pathlib.Path(__file__).resolve().parents[1];SRC=ROOT/'data_sources';ASSETS=ROOT/'assets/data';DATE='2026-12-18'
def read(n):return json.loads((SRC/n).read_text())
def write(p,j):p.write_text(json.dumps(j,ensure_ascii=False,indent=2)+'\n')
ring=read('mkad.geojson')['features'][0]['geometry']['coordinates'][0]
def inside(lat,lon):
 c=False
 for a,b in zip(ring,ring[1:]+ring[:1]):
  x,y=a;xx,yy=b
  if (y>lat)!=(yy>lat) and lon<(xx-x)*(lat-y)/(yy-y)+x:c=not c
 return c

def source(url,kind='directory'):return {'url':url,'type':kind,'retrieved_at':DATE}
def new(i,name,category,address,lat,lon,url,status,summary):
 return dict(id=i,name=name,category=category,address=address,lat=lat,lon=lon,coordinate_status=status,address_status='source_address',summary=summary,evidence_status='directory',quiet_evidence='Местоположение подтверждено открытым источником. Данных для уверенного вывода о тишине пока недостаточно.',review_sample_count=0,confidence='location_only',checked_at=DATE,sources=[source(url)],guide_text=f'{name}. Сделайте паузу и оглядитесь. '+({'cafe':'Выберите удобное место для короткого отдыха.','park':'На развилке выберите аллею, по которой хочется идти медленнее.','garden':'Присмотритесь к деревьям и свету между ветвями.','gallery':'Отложите телефон и дайте себе время рассмотреть то, что привлекло внимание.','embankment':'Посмотрите на течение воды и отражения на её поверхности.'}.get(category,'Продолжайте прогулку в своём ритме.')),guide_kind='atmospheric_template',access_verified=False,opening_hours=None,route_eligible=category!='cafe',waterfront=category=='embankment')

# Underground/ground metro lines; MCC/MCD are separate systems, not silently counted as metro.
stations=[];station_exclusions=[]
for line in read('hh_metro.json')['lines']:
 if line['id']=='11' or line['name'].startswith('МЦ'):continue # obsolete Kakhovskaya line, now BKL
 for s in line['stations']:
  if line['id']=='98' and s['name'] in ['Авиамоторная','Лефортово','Электрозаводская']:continue # Temporary Nekrasovskaya assignment ended 2023; all three retained on BKL.
  if not inside(s['lat'],s['lng']):station_exclusions.append({'id':s['id'],'name':s['name'],'line':line['name'].strip()});continue
  p=new('metro-'+s['id'],s['name'],'metro',line['name'].strip()+('' if line['name'].strip().endswith('линия') else ' линия')+' · станционная точка',s['lat'],s['lng'],'https://api.hh.ru/metro/1','transport_directory','Начало прогулки от станции метро. Координата относится к станции, а не к конкретному выходу.')
  p.update(line=line['name'].strip(),line_color=line['hex_color'],inside_mkad=True,coordinate_status='station_center',route_eligible=False);stations.append(p)
stations.sort(key=lambda p:(p['name'].casefold(),p['line']))
metro={'meta':{'updated_at':DATE,'total_stations':len(stations),'unique_names':len(set(x['name'] for x in stations)),'scope':'Метро внутри полигона МКАД; платформы разных линий отдельными записями. МЦК и МЦД не входят.','source':'https://api.hh.ru/metro/1','boundary_source':'https://github.com/karen07/moscow-geo/blob/main/geojson/mkad.geojson','coordinate_notice':'Центры станций из справочника, не отдельные выходы.','topology_corrections_source':'https://mosmetro.ru/news/details/2284?news=2284','topology_corrections':'Исключены устаревшая Каховская линия и временные записи трёх станций БКЛ на Некрасовской линии.','excluded_outside_mkad':len(station_exclusions)},'stations':stations}
write(ASSETS/'metro.json',metro)

seed=read('seed_places.json');places=seed['places'];byid={p['id']:p for p in places};pending=[];merged=[]
# Known matches are explicit so distinct nearby gardens never merge by proximity alone.
alias={35295:'msk-003',35296:'msk-004',35562:'msk-039',35563:'msk-029',42747:'msk-028',8799:'msk-026',95853:'msk-032',80299:'msk-020'}
# These catalogue entries are subvenues, duplicate whole parks, or lack a usable address.
skip={52524:'Площадь внутри ВДНХ, не отдельный парк',52527:'Аллея внутри ВДНХ, не отдельный парк',64805:'Контактная ферма, не тихий парк',80414:'Дублирует парк Кузьминки',72966:'Парк аттракционов: не подходит тихой коллекции'}
for x in read('culture_parks.json'):
 if x['id'] in skip:pending.append({**x,'reason':skip[x['id']]});continue
 coords=(x.get('location') or {}).get('coordinates');addr=re.sub(r'\s+',' ',x.get('address') or '').strip()
 if not coords or addr in ['г. Москва','Москва']:
  pending.append({**x,'reason':'В источнике нет адреса, пригодного для карточки; не подставляем вымышленный номер дома.'});continue
 lon,lat=coords;category='garden' if x['id'] in [35295,35296,42747] else 'park'
 name=re.sub(r'\s+',' ',x['name']).strip()
 p=new('culture-'+str(x['id']),name,category,addr,lat,lon,x['url'],'directory_point','Зелёная остановка из каталога «Культура.РФ». Тишина зависит от участка парка, мероприятий и времени прогулки.')
 p['waterfront']=any(t in name.lower() for t in ['пруд','яуза','тушино','левобереж','химки-2'])
 if x['id']==106120:p['summary']='Большая прогулочная территория ВДНХ. Центральные аллеи могут быть многолюдными; для спокойной паузы выбирайте боковые дорожки.'
 if x.get('website'):p['sources'].append(source(x['website'],'official_website'))
 old=byid.get(alias.get(x['id']))
 if old:
  old.update(address=addr,lat=lat,lon=lon,coordinate_status='directory_point',address_status='source_address',checked_at=DATE)
  old['sources']+=p['sources'];merged.append({'culture_id':x['id'],'place_id':old['id']})
 else:places.append(p)

# Exact building numbers only. A road centroid or a neighbour is not a geocoded venue.
def house(v):
 s=v.lower().replace('ё','е').replace('c','с');s=re.sub(r'строение|стр\.?|ст\.?','с',s);s=re.sub(r'корпус|корп\.?','к',s);return re.sub(r'[\s.,]','',s)
def expected_house(a):
 m=re.search(r'(\d+[а-яa-z]?(?:/\d+[а-яa-z]?)?(?:\s*(?:к|корпус|корп|с|стр|ст)[.]?\s*\d+[а-яa-z]?)*)(?:\s*)$',a.lower())
 return house(m.group(1)) if m else None

def street_match(address,road):
 s=address.lower().replace('ё','е');r=road.lower().replace('ё','е');s=s[:s.rfind(',')] if ',' in s[8:] else s
 ignored={'москва','улица','ул','переулок','проспект','пр','т','кт','бульвар','шоссе','набережная','проезд','я','й','ой','ый','б','ст','с','д'}
 a={w for w in re.findall('[а-я]+',s) if w not in ignored and len(w)>2};b={w for w in re.findall('[а-я]+',r) if w not in ignored and len(w)>2}
 return bool(a&b)

def geocoded(row):
 a=row['address'];want=expected_house(a)
 if not want:return None
 for x in geocache.get(a,[]):
  ad=x.get('address',{})
  if house(ad.get('house_number',''))==want and street_match(a,ad.get('road','')) and ad.get('city')=='Москва':return float(x['lat']),float(x['lon']),f"https://www.openstreetmap.org/{x['osm_type']}/{x['osm_id']}"
 for x in photoncache.get(a,{}).get('features',[]):
  p=x['properties'];lon,lat=x['geometry']['coordinates']
  if house(p.get('housenumber',''))==want and street_match(a,p.get('street','')) and p.get('city')=='Москва':
   t={'W':'way','N':'node','R':'relation'}.get(p.get('osm_type'),'node');return lat,lon,f"https://www.openstreetmap.org/{t}/{p['osm_id']}"
 return None
geocache=read('geocoding.json');photoncache=read('photon_geocoding.json') if (SRC/'photon_geocoding.json').exists() else {}
other=read('other_geocoded_inputs.json') if (SRC/'other_geocoded_inputs.json').exists() else read('other_cafes.json')
for row in read('surf_official_addresses.json')+other:
 g=(row['lat'],row['lon'],row['source']) if 'lat' in row else geocoded(row)
 if not g or not inside(g[0],g[1]):pending.append({**row,'reason':'Нет точного совпадения дома и улицы в геокодере либо точка вне МКАД.'});continue
 lat,lon,osm=g;slug=hashlib.sha256((row['name']+'|'+row['address']).encode()).hexdigest()[:12]
 category=row.get('category','cafe');p=new('venue-'+slug,row['name'],category,row['address'],lat,lon,row['source'],'official_venue_point' if 'lat' in row else 'address_geocoded',row.get('summary') or ('Кофейня Surf Coffee для паузы во время прогулки. Музыка и заполненность различаются от точки к точке.' if row['name'].startswith('Surf') else 'Кофейня для остановки с чашкой кофе. Спокойную атмосферу стоит оценить по времени визита.'))
 p['sources'].append(source(osm,'geocoding_osm'));p['geocoded_house_number']=expected_house(row['address']);p['brand']='Surf Coffee' if row['name'].startswith('Surf') else row['name'].split(' · ')[0];places.append(p)
for fn in ['culture_galleries.json','culture_galleries_more.json']:
 for x in read(fn):
  if 'error' in x:pending.append(x);continue
  lon,lat=x['location']['coordinates'];p=new('culture-'+str(x['id']),re.sub(r'\s+',' ',x['name']),'gallery',x['address'],lat,lon,x['url'],'directory_point','Выставочная остановка для неспешного знакомства с искусством. Перед посещением проверьте программу и условия входа: на выставки может понадобиться билет.')
  if x.get('website'):p['sources'].append(source(x['website'],'official_website'))
  places.append(p)
for x in read('embankments.json'):
 p=new(x['id'],x['name'],x['category'],x['address'],x['lat'],x['lon'],x['source'],x['coordinate_status'],x['summary']);p.update(route_waypoints=x['route_waypoints'],waterfront=True,osm_way_id=x['osm_way_id']);places.append(p)

# Additional public neighbourhood greens and specialty cafes. Keep existing IDs/favourites.
def norm_name(name):
 return ' '.join(re.findall('[а-яa-z0-9]+',name.lower().replace('ё','е')))
def close(a,b,meters):
 return math.hypot((a['lat']-b['lat'])*111195,(a['lon']-b['lon'])*62500)<meters
expanded={'greens_added':0,'greens_merged':0,'cafes_added':0}
green_names={}
for x in read('neighborhood_parks.json'):
 if not inside(x['lat'],x['lon']):continue
 name=re.sub(r'^ОО\s+','',x['name']).strip()
 if re.search('детск.+сад|территор.+школ|дошкольн|эстрад|танцплощад|газон|объект озеленения',name,re.I):continue
 if not re.search('парк|сквер|сад|бульвар|аллея|долина|набереж|роща|пруд|зона отдыха|поле',name,re.I):continue
 key=norm_name(name)
 existing=next((p for p in places if p['category'] in ['park','garden'] and close(p,x,600) and (
   norm_name(p['name'])==key or norm_name(p['name']) in key or key in norm_name(p['name']))),None)
 if existing:
  if x['source'] not in [q['url'] for q in existing['sources']]:existing['sources'].append(source(x['source'],'registry_mirror'))
  expanded['greens_merged']+=1
  continue
 if any(close(p,x,180) and difflib.SequenceMatcher(None,re.sub(r'\b(парк|сквер|сад|имени|им)\b','',norm_name(p['name'])).strip(),re.sub(r'\b(парк|сквер|сад|имени|им)\b','',key).strip()).ratio()>.82 for p in places if p['category'] in ['park','garden']):continue
 if any(close(p,x,50) and difflib.SequenceMatcher(None,norm_name(p['name']),key).ratio()>.70 for p in places if p['category'] in ['park','garden']):continue
 slug=hashlib.sha256((key+'|'+x['address']).encode()).hexdigest()[:14]
 if any(p['id']=='green-'+slug for p in places):continue
 p=new('green-'+slug,name,x['category'],x['address'],x['lat'],x['lon'],x['source'],'registry_mirror_point','Зелёная территория для прогулки из городского реестра. Доступ и загруженность зависят от места и времени.')
 p['sources'][0]['type']='registry_mirror'
 p['upstream_registry_reference']=x['upstream']
 places.append(p);expanded['greens_added']+=1
for x in read('supplement_cafes.json'):
 if not inside(x['lat'],x['lon']):continue
 if any(p['category']=='cafe' and close(p,x,120) and (norm_name(x['name']) in norm_name(p['name']) or norm_name(p['name']) in norm_name(x['name'])) for p in places):continue
 slug=hashlib.sha256((x['name']+'|'+x['address']).encode()).hexdigest()[:14]
 p=new('coffee-'+slug,x['name'],'cafe',x['address'],x['lat'],x['lon'],x['source'],x['coordinate_status'],x.get('summary','Спешелти-кофейня для остановки во время прогулки. Уровень музыки и загруженность стоит оценить по времени визита.'))
 p['brand']=x.get('brand',x['name']);p['route_eligible']=True
 places.append(p);expanded['cafes_added']+=1
if (SRC/'park_walkways.json').exists():
 for x in read('park_walkways.json'):
  p=next((p for p in places if p['id']==x['place_id']),None)
  if p:
   p.update(route_waypoints=x['route_waypoints'],lat=x['lat'],lon=x['lon'],coordinate_status='osm_walkway')
   p['sources'].append(source(x['source'],'osm_walkway'))

# Short spoken facts are editorial paraphrases of the named primary sources.
for row in read('guide_facts.json'):
 p=next(p for p in places if p['id']==row['place_id'])
 p['guide_facts']=row['text']
 p['sources'].append(source(row['source'],'guide_facts'))
# The old park domain is now unrelated; keep the culture registry as provenance.
for p in places:
 p['sources']=[x for x in p['sources'] if 'park-dubki.ru' not in x['url']]

reviews=seed.get('review_evidence',[])
def evidence(p,url,excerpt,analysis,status='review_signal'):
 e={'id':'expansion-review-'+str(len(reviews)+1),'place_id':p['id'],'source_url':url,'excerpt':excerpt,'retrieved_at':DATE,'published_at':None,'coverage':'search_excerpt_only','analysis':analysis};reviews.append(e);p['sources'].append(source(url,'review_search_excerpt'));p.update(evidence_status=status,quiet_evidence=analysis,review_sample_count=p['review_sample_count']+1,confidence='limited')
for p in places:
 if p['name']=='Surf Coffee × Botanica':
  analysis='Фрагменты отзывов противоречат друг другу: есть упоминание тихой музыки, но также жалобы на громкую музыку и большое число гостей. Это атмосферная кофейня, тишина не подтверждена.'
  evidence(p,'https://yandex.com/maps/org/surf_coffee_x_botanica/28707164739/reviews/?page=3','тихая и ненавязчивая музыка',analysis,'review_mixed')
  evidence(p,'https://www.tbank.ru/reviews/company/surf-coffee/13746/point-of-sale/36710774/','В кафе очень много людей и громко играет музыка, поэтому довольно шумно.',analysis,'review_mixed');p['route_eligible']=False
 if p['name']=='Кооператив Чёрный · Лялин переулок':
  evidence(p,'https://yandex.com/maps/org/kooperativ_chyorny/135733463461/reviews/','хорошей негромкой музыки','В доступном фрагменте отзыва упоминается негромкая музыка. Время визита и загруженность неизвестны; выборка ограничена.');p['route_eligible']=True
 if p['name']=='Skuratov Coffee · Калашный переулок':
  evidence(p,'https://loocl.ru/maps/moskva/restorany/skuratov-coffee-kalashnyy-pereulok','в утренние часы (до 11 утра) и ближе к вечеру (после 19 вечера), у нас более спокойные периоды','В доступном фрагменте ответа заведения рекомендуют утро до 11 и вечер после 19 как менее загруженные периоды. Это ограниченное свидетельство, не гарантия тишины.');p['route_eligible']=True

# Stable IDs and no duplicates after explicit merging; retain legacy IDs for saved favourites.
assert len({p['id'] for p in places})==len(places)
assert not any(re.search('drinkit|дринкит|french coffee|френч кофе|cofix|кофикс',p['name'],re.I) for p in places)
counts=dict(collections.Counter(p['category'] for p in places))
meta={'title':'Московский тихий маршрут','updated_at':DATE,'neighborhood_expansion':expanded,'total_places':len(places),'categories':counts,'metro_station_points':len(stations),'review_evidence_places':sum(p['review_sample_count']>0 for p in places),'positive_quiet_review_places':sum(p['evidence_status']=='review_signal' for p in places),'surf_coffee_locations':sum(p.get('brand')=='Surf Coffee' for p in places),'culture_parks_processed':49,'culture_parks_added_or_updated':len([x for x in read('culture_parks.json') if x['id'] not in skip and x['address']!='г. Москва']),'coordinate_notice':'Новые координаты — из открытых справочников, точного геокодирования зданий и пешеходных дорожек OSM. У части первоначальных записей координаты примерные. Центры парков и станций не равны входам.','methodology':'Сохранены адреса, координаты, ссылки и дата чтения источников. Нет геокодирования по середине улицы вместо здания. Отзывы — ограниченные поисковые фрагменты; противоречия отмечены отдельно. Неуверенные записи остаются в очереди проверки.','automatic_updates':False,'licenses':['© OpenStreetMap contributors, ODbL 1.0; Nominatim / Photon','Граница МКАД: karen07/moscow-geo, GPL-3.0 repository','Адреса кофеен: официальные сайты сетей / справочники','Парки и музеи: Культура.РФ; фактические поля адреса и координат','Районные зелёные территории: Москваер, зеркало реестра data.mos.ru №1465; фактические названия, адреса и координаты']}
data={'meta':meta,'places':places,'review_evidence':reviews};write(ASSETS/'places.json',data);write(SRC/'pending_verification.json',pending);write(SRC/'station_exclusions.json',station_exclusions);write(SRC/'merged_records.json',merged)

out=ROOT/'database';out.mkdir(exist_ok=True);db=out/'moscow_quiet_route.sqlite';db.unlink(missing_ok=True)
con=sqlite3.connect(db);con.execute('PRAGMA foreign_keys=ON');con.executescript('''
CREATE TABLE metadata(key TEXT PRIMARY KEY, value_json TEXT NOT NULL);
CREATE TABLE places(id TEXT PRIMARY KEY,name TEXT NOT NULL,category TEXT NOT NULL,address TEXT NOT NULL,lat REAL NOT NULL CHECK(lat BETWEEN -90 AND 90),lon REAL NOT NULL CHECK(lon BETWEEN -180 AND 180),coordinate_status TEXT NOT NULL,evidence_status TEXT NOT NULL,waterfront INTEGER NOT NULL,record_json TEXT NOT NULL);
CREATE INDEX places_category ON places(category); CREATE INDEX places_coordinates ON places(lat,lon);
CREATE TABLE stations(id TEXT PRIMARY KEY,name TEXT NOT NULL,line TEXT NOT NULL,lat REAL NOT NULL,lon REAL NOT NULL,inside_mkad INTEGER NOT NULL CHECK(inside_mkad=1),record_json TEXT NOT NULL);
CREATE INDEX stations_search ON stations(name,line);
CREATE TABLE sources(place_id TEXT NOT NULL REFERENCES places(id),url TEXT NOT NULL,type TEXT NOT NULL,retrieved_at TEXT NOT NULL,PRIMARY KEY(place_id,url,type));
CREATE TABLE review_evidence(id TEXT PRIMARY KEY,place_id TEXT NOT NULL REFERENCES places(id),source_url TEXT NOT NULL,excerpt TEXT NOT NULL,analysis TEXT NOT NULL,retrieved_at TEXT NOT NULL);
CREATE TABLE route_waypoints(place_id TEXT NOT NULL REFERENCES places(id),sequence INTEGER NOT NULL,lat REAL NOT NULL,lon REAL NOT NULL,PRIMARY KEY(place_id,sequence));
''')
for k,v in meta.items():con.execute('INSERT INTO metadata VALUES (?,?)',(k,json.dumps(v,ensure_ascii=False)))
for p in places:
 con.execute('INSERT INTO places VALUES (?,?,?,?,?,?,?,?,?,?)',(p['id'],p['name'],p['category'],p['address'],p['lat'],p['lon'],p['coordinate_status'],p['evidence_status'],int(p.get('waterfront',False)),json.dumps(p,ensure_ascii=False)))
 for s in p['sources']:con.execute('INSERT OR IGNORE INTO sources VALUES (?,?,?,?)',(p['id'],s['url'],s['type'],s['retrieved_at']))
 for i,c in enumerate(p.get('route_waypoints',[])):con.execute('INSERT INTO route_waypoints VALUES (?,?,?,?)',(p['id'],i,*c))
for p in stations:con.execute('INSERT INTO stations VALUES (?,?,?,?,?,?,?)',(p['id'],p['name'],p['line'],p['lat'],p['lon'],1,json.dumps(p,ensure_ascii=False)))
for e in reviews:con.execute('INSERT INTO review_evidence VALUES (?,?,?,?,?,?)',(e['id'],e['place_id'],e['source_url'],e['excerpt'],e['analysis'],e['retrieved_at']))
con.commit();assert con.execute('PRAGMA integrity_check').fetchone()[0]=='ok';assert con.execute('PRAGMA foreign_key_check').fetchall()==[];con.close()
write(out/'database_report.json',meta)
print(json.dumps(meta,ensure_ascii=False,indent=2));print('Pending research records',len(pending))
