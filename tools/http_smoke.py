"""Exercise the running application and record measurements, without private text/GPS."""
import argparse,concurrent.futures,io,json,pathlib,statistics,time,urllib.request,urllib.error,wave
ROOT=pathlib.Path(__file__).resolve().parents[1]

def main():
 p=argparse.ArgumentParser();p.add_argument('--base',default='http://127.0.0.1:8877');p.add_argument('--voice',action='store_true');args=p.parse_args()
 def get(path):
  start=time.monotonic()
  with urllib.request.urlopen(args.base+path,timeout=10) as r:data=r.read();assert r.status==200
  return data,(time.monotonic()-start)*1000
 health=json.loads(get('/healthz')[0]);assert health['version']=='0.7.0'
 ready=json.loads(get('/readyz')[0]);assert ready['free'] and not ready['requires_key']
 with concurrent.futures.ThreadPoolExecutor(max_workers=5) as pool:latencies=sorted(pool.map(lambda _:get('/healthz')[1],range(100)))
 result={'version':health['version'],'requests':100,'concurrency':5,'health_p50_ms':round(statistics.median(latencies),2),'health_p95_ms':round(latencies[94],2),'errors':0}
 if args.voice:
  payload={'text':'<speak>Пройдитесь по парку.</speak> [[pause 1]] Здесь можно сделать небольшую остановку.','speed':1.0}
  request=urllib.request.Request(args.base+'/api/voice',data=json.dumps(payload).encode(),headers={'Content-Type':'application/json'})
  start=time.monotonic()
  with urllib.request.urlopen(request,timeout=30) as r:audio=r.read();assert r.headers['Content-Type']=='audio/wav'
  with wave.open(io.BytesIO(audio),'rb') as f:result['voice_seconds']=round(f.getnframes()/f.getframerate(),2)
  result['voice_request_ms']=round((time.monotonic()-start)*1000,2)
  (ROOT/'qa/http-voice.wav').write_bytes(audio)
 assert result['health_p95_ms']<2000,'Local pilot health endpoint exceeded 2-second p95 gate'
 (ROOT/'qa/http-smoke.json').write_text(json.dumps(result,indent=2));print(json.dumps(result))
if __name__=='__main__':main()
