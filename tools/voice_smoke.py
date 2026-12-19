import io,json,pathlib,sys,time,wave
ROOT=pathlib.Path(__file__).resolve().parents[1];sys.path.insert(0,str(ROOT/'server'))
from local_voice import LocalVoice,normalize_speech
if __name__=='__main__':
    engine=LocalVoice();started=time.monotonic();engine.load();load_ms=(time.monotonic()-started)*1000
    raw='<speak>Привет! Давайте прогуляемся в своём темпе.</speak> [[pause 1]] [break] Заглянем в парк, а затем сделаем паузу в кофейне.'
    text=normalize_speech(raw);started=time.monotonic();audio=engine.synthesize(text,1.0);elapsed=time.monotonic()-started
    with wave.open(io.BytesIO(audio),'rb') as f:
        duration=f.getnframes()/f.getframerate();assert duration>2 and f.getnchannels()==1
        rate=f.getframerate()
    assert all(x not in text for x in ('<','[[','break'))
    out=ROOT/'qa';out.mkdir(exist_ok=True)
    (out/'voice-smoke.wav').write_bytes(audio)
    result={'engine':'Piper','model':engine.model,'load_ms':round(load_ms,2),'synthesis_ms':round(elapsed*1000,2),'audio_seconds':round(duration,2),'sample_rate':rate,'rtf':round(elapsed/duration,4),'text':text,'requires_api_key':False}
    (out/'voice-smoke.json').write_text(json.dumps(result,ensure_ascii=False,indent=2));print(json.dumps(result,ensure_ascii=False))
