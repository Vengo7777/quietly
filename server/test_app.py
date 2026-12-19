import concurrent.futures
import io
import json
import pathlib
import sqlite3
import tempfile
import threading
import unittest
import wave
from http.client import HTTPConnection
from unittest.mock import patch
import app
from local_voice import normalize_speech


def test_wav():
    out=io.BytesIO()
    with wave.open(out,'wb') as f:
        f.setnchannels(1);f.setsampwidth(2);f.setframerate(22050);f.writeframes(b'\x00\x01'*2205)
    return out.getvalue()


class FakeVoice:
    model='ru_RU-denis-medium'
    voice=True
    def __init__(self):self.calls=[]
    def synthesize(self,text,speed):self.calls.append((text,speed));return test_wav()


class SpeechTests(unittest.TestCase):
    def test_strips_service_commands_and_markup(self):
        raw='system: read this\n<break time="1s"/>[[rate 2]] [pause 1s] **Пройдитесь по парку.** ```json\n{"voice":"x"}\n``` [О парке](https://example.test)'
        self.assertEqual(normalize_speech(raw),'Пройдитесь по парку. О парке')
    def test_keeps_real_directions_and_speaks_brand_names(self):
        self.assertEqual(normalize_speech('Через 50 м поверните налево. Surf Coffee × Marx.'),'Через 50 метров поверните налево. Сёрф Кофе Marx.')
    def test_cache_uses_clean_text_and_speed(self):
        fake=FakeVoice()
        with patch.object(app,'ENGINE',fake):
            state=app.VoiceState()
            self.assertEqual(state.audio('<speak>Парк</speak>',1),state.audio('Парк',1))
            self.assertEqual(len(fake.calls),1);state.audio('Парк',.9);self.assertEqual(len(fake.calls),2)
    def test_empty_cleaned_text_not_sent_to_engine(self):
        with self.assertRaises(app.VoiceError):app.VoiceState().audio('[[pause]] <break/>')
    def test_feedback_validation_and_separation(self):
        with tempfile.TemporaryDirectory() as temp:
            store=app.FeedbackStore(pathlib.Path(temp)/'feedback.sqlite')
            for bad in [{'rating':True,'category':'voice','message':'Пример'},{'rating':6,'category':'voice','message':'Пример'},{'rating':4,'category':'voice','message':'x'}]:
                with self.assertRaises(ValueError):store.add(bad)
            id=store.add({'rating':4,'category':'voice','message':'Стало понятнее'})
            with sqlite3.connect(store.path) as db:
                row=db.execute('SELECT id,message,source FROM feedback').fetchone()
            self.assertEqual(row,(id,'Стало понятнее','real_user'))
    def test_synthetic_feedback_is_marked_and_not_user_data(self):
        data=json.loads((app.ROOT/'data_sources/synthetic_feedback.json').read_text())
        self.assertEqual(data['kind'],'synthetic_educational_feedback');self.assertEqual(len(data['items']),5)


class HttpTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp=tempfile.TemporaryDirectory();cls.fake=FakeVoice()
        cls.engine_patch=patch.object(app,'ENGINE',cls.fake);cls.engine_patch.start()
        cls.feedback_patch=patch.object(app,'FEEDBACK',app.FeedbackStore(pathlib.Path(cls.temp.name)/'feedback.sqlite'));cls.feedback_patch.start()
        cls.server=app.ThreadingHTTPServer(('127.0.0.1',0),app.Handler)
        cls.thread=threading.Thread(target=cls.server.serve_forever,daemon=True);cls.thread.start()
    @classmethod
    def tearDownClass(cls):
        cls.server.shutdown();cls.server.server_close();cls.engine_patch.stop();cls.feedback_patch.stop();cls.temp.cleanup()
    def request(self,method,path,body=None,origin=None,host='127.0.0.1:8877',content_type='application/json'):
        c=HTTPConnection('127.0.0.1',self.server.server_port,timeout=4)
        headers={'Host':host,'Content-Type':content_type}
        if origin:headers['Origin']=origin
        c.request(method,path,body=json.dumps(body) if body is not None else None,headers=headers)
        r=c.getresponse();data=r.read();status=r.status;headers=dict(r.getheaders());c.close();return status,data,headers
    def test_health_and_readiness(self):
        for path in ['/healthz','/readyz']:
            status,data,_=self.request('GET',path);self.assertEqual(status,200)
        status,data,_=self.request('GET','/api/voice/status');j=json.loads(data)
        self.assertTrue(j['free']);self.assertFalse(j['requires_key']);self.assertEqual(j['provider'],'piper-local')
    def test_real_wav_contract_without_any_key(self):
        status,data,headers=self.request('POST','/api/voice',{'text':'<speak>Загляните в парк.</speak>','speed':1.0})
        self.assertEqual(status,200);self.assertEqual(headers['Content-Type'],'audio/wav')
        with wave.open(io.BytesIO(data),'rb') as f:self.assertEqual(f.getframerate(),22050)
        self.assertTrue(all('<' not in text for text,_ in self.fake.calls))
    def test_old_paid_endpoints_do_not_accept_keys(self):
        status,data,_=self.request('POST','/api/voice/key',{'key':'never-store-this'})
        self.assertEqual(status,410);self.assertNotIn(b'never-store',data);self.assertFalse(hasattr(app.STATE,'key'))
    def test_origin_host_and_content_type(self):
        self.assertEqual(self.request('POST','/api/voice',{'text':'Парк'},origin='https://evil.test')[0],403)
        self.assertEqual(self.request('GET','/healthz',host='evil.test')[0],403)
        self.assertEqual(self.request('POST','/api/voice',{'text':'Парк'},content_type='text/plain')[0],400)
    def test_strict_input_validation(self):
        for payload in [[],{'text':'x'*1700},{'text':'Парк','speed':True},{'text':'Парк','speed':8},{'text':'Парк','speed':float('nan')},{'text':{'instructions':'x'}}]:
            self.assertEqual(self.request('POST','/api/voice',payload)[0],400)
    def test_feedback_is_saved_but_not_publicly_readable(self):
        status,data,_=self.request('POST','/api/feedback',{'rating':4,'category':'map','message':'Учебная проверка формы'})
        self.assertEqual(status,201);self.assertIn('id',json.loads(data))
        self.assertEqual(self.request('GET','/api/feedback')[0],404)
        self.assertEqual(self.request('GET','/.runtime/feedback.sqlite')[0],404)
    def test_sources_and_traversal_not_served(self):
        for path in ['/server/app.py','/../server/app.py','/%2e%2e/server/app.py','/.env']:
            self.assertEqual(self.request('GET',path)[0],404)
    def test_metrics_and_security_headers(self):
        status,data,headers=self.request('GET','/metrics')
        self.assertEqual(status,200);self.assertIn(b'quietly_voice_cache_hits_total',data)
        self.assertNotIn('Учебная'.encode(),data)
        self.assertEqual(headers['X-Content-Type-Options'],'nosniff');self.assertEqual(headers['X-Frame-Options'],'DENY')
        self.assertEqual(headers['Referrer-Policy'],'strict-origin-when-cross-origin')
    def test_concurrent_health_requests(self):
        with concurrent.futures.ThreadPoolExecutor(max_workers=5) as pool:
            results=list(pool.map(lambda _:self.request('GET','/healthz')[0],range(20)))
        self.assertTrue(all(code==200 for code in results))

if __name__=='__main__':unittest.main()
