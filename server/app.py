"""Quietly local pilot: neural guide, feedback, health and private diagnostics."""
import collections
import hashlib
import json
import math
import os
import pathlib
import sqlite3
import threading
import time
import uuid
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse
from local_voice import LocalVoice, normalize_speech

ROOT = pathlib.Path(__file__).resolve().parents[1]
VERSION = '0.7.0'
INSTANCE = os.environ.get('QUIET_INSTANCE_ID','')
WEB_ROOT = pathlib.Path(os.environ.get('QUIET_WEB_ROOT', str(ROOT / 'build/web')))
RUNTIME = pathlib.Path(os.environ.get('QUIET_RUNTIME_DIR', str(ROOT / '.runtime')))
HOST = os.environ.get('QUIET_BIND', '127.0.0.1')
PORT = int(os.environ.get('QUIET_PORT', '8877'))
ENGINE = LocalVoice(os.environ.get('QUIET_MODELS_DIR'))


class VoiceError(Exception):
    def __init__(self, code, message):
        super().__init__(message)
        self.code, self.message = code, message


class Metrics:
    def __init__(self):
        self.lock = threading.Lock()
        self.started = time.monotonic()
        self.requests = collections.Counter()
        self.syntheses = self.cache_hits = self.voice_errors = 0
        self.voice_seconds = 0.

    def render(self):
        with self.lock:
            rows = ['# TYPE quietly_requests_total counter']
            for (method, route, status), count in sorted(self.requests.items()):
                rows.append(f'quietly_requests_total{{method="{method}",route="{route}",status="{status}"}} {count}')
            rows += [f'quietly_uptime_seconds {time.monotonic()-self.started:.3f}',
                     f'quietly_voice_ready {int(ENGINE.voice is not None)}',
                     f'quietly_voice_syntheses_total {self.syntheses}',
                     f'quietly_voice_cache_hits_total {self.cache_hits}',
                     f'quietly_voice_errors_total {self.voice_errors}',
                     f'quietly_voice_duration_seconds_sum {self.voice_seconds:.6f}']
            return ('\n'.join(rows)+'\n').encode()


METRICS = Metrics()


class VoiceState:
    def __init__(self):
        self.lock = threading.RLock()
        self.cache = collections.OrderedDict()
        self.cache_size = 0
        self.requests = collections.deque()
        self.slot = threading.BoundedSemaphore(1)

    def audio(self, text, speed=1.0):
        text = normalize_speech(text)
        if not text:
            raise VoiceError('empty_text', 'В реплике нет текста для озвучки.')
        digest = hashlib.sha256((ENGINE.model+str(speed)+text).encode()).hexdigest()
        with self.lock:
            if digest in self.cache:
                self.cache.move_to_end(digest)
                with METRICS.lock:
                    METRICS.cache_hits += 1
                return self.cache[digest]
            now = time.monotonic()
            while self.requests and self.requests[0] < now-60:
                self.requests.popleft()
            if len(self.requests) >= 30:
                raise VoiceError('rate_limit', 'Подождите немного перед следующей репликой.')
            self.requests.append(now)
        if not self.slot.acquire(blocking=False):
            raise VoiceError('busy', 'Гид готовит другую реплику. Повторите через секунду.')
        start = time.monotonic()
        try:
            result = ENGINE.synthesize(text, speed)
        except Exception:
            with METRICS.lock:
                METRICS.voice_errors += 1
            raise VoiceError('local_voice', 'Локальная озвучка недоступна. Переоткройте просмотр приложения.')
        finally:
            self.slot.release()
        with METRICS.lock:
            METRICS.syntheses += 1
            METRICS.voice_seconds += time.monotonic()-start
        with self.lock:
            previous = self.cache.pop(digest, b'')
            self.cache[digest] = result
            self.cache_size += len(result)-len(previous)
            while self.cache_size > 32*1024*1024 and self.cache:
                _, data = self.cache.popitem(last=False)
                self.cache_size -= len(data)
        return result


STATE = VoiceState()


class FeedbackStore:
    def __init__(self, path):
        self.path = pathlib.Path(path)

    def add(self, data):
        rating, category, message = data.get('rating'), data.get('category'), data.get('message')
        if type(rating) is not int or not 1 <= rating <= 5 or category not in ('voice','map','route','places','other') or not isinstance(message, str) or not 3 <= len(message.strip()) <= 1000:
            raise ValueError('Проверьте оценку, тему и текст отзыва (от 3 до 1000 символов).')
        self.path.parent.mkdir(parents=True, exist_ok=True)
        with sqlite3.connect(self.path, timeout=5) as db:
            db.execute('CREATE TABLE IF NOT EXISTS feedback (id TEXT PRIMARY KEY, created_at TEXT NOT NULL, rating INTEGER NOT NULL, category TEXT NOT NULL, message TEXT NOT NULL, source TEXT NOT NULL)')
            id = str(uuid.uuid4())
            db.execute("INSERT INTO feedback VALUES (?,datetime('now'),?,?,?,'real_user')", (id,rating,category,message.strip()))
        return id


FEEDBACK = FeedbackStore(RUNTIME / 'feedback.sqlite')


class Handler(SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        self.request_started = time.monotonic()
        super().__init__(*args, directory=str(WEB_ROOT), **kwargs)

    def safe_origin(self):
        allowed_hosts = {'127.0.0.1:'+str(PORT), 'localhost:'+str(PORT)}
        allowed_hosts.update(filter(None, os.environ.get('QUIET_ALLOWED_HOSTS','').split(',')))
        host, origin = self.headers.get('Host',''), self.headers.get('Origin')
        origins = {'http://'+h for h in allowed_hosts}
        origins.update(filter(None, os.environ.get('QUIET_ALLOWED_ORIGINS','').split(',')))
        return host in allowed_hosts and (origin is None or origin in origins)

    def send_response(self, code, message=None):
        path = urlparse(self.path).path
        route = path if path in ('/api/voice','/api/voice/status','/api/feedback','/healthz','/readyz','/metrics') else 'static'
        with METRICS.lock:
            METRICS.requests[(self.command,route,code)] += 1
        super().send_response(code,message)

    def end_headers(self):
        self.send_header('X-Content-Type-Options','nosniff')
        # OSM requires the real website Referer. Send only the origin across sites,
        # never a route, query string or other page details.
        self.send_header('Referrer-Policy','strict-origin-when-cross-origin')
        self.send_header('X-Frame-Options','DENY')
        super().end_headers()

    def reply(self, status, data, mime='application/json'):
        body = json.dumps(data,ensure_ascii=False).encode() if isinstance(data,dict) else data
        self.send_response(status)
        self.send_header('Content-Type',mime)
        self.send_header('Content-Length',str(len(body)))
        self.send_header('Cache-Control','no-store')
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if not self.safe_origin():
            self.reply(403,{'error':'origin'}); return
        path = urlparse(self.path).path
        if path == '/healthz':
            self.reply(200,{'status':'ok','version':VERSION}); return
        if path in ('/api/voice/status','/readyz'):
            ready = ENGINE.voice is not None
            self.reply(200 if path != '/readyz' or ready else 503, {
                'configured':ready,'ready':ready,'verified':ready,'available':ready,
                'instance_id':INSTANCE,'provider':'piper-local','model':ENGINE.model,'voice':'denis',
                'free':True,'requires_key':False,'version':VERSION,
                'disclosure':'Локальный нейроголос. Текст не отправляется в облако.'}); return
        if path == '/metrics':
            self.reply(200,METRICS.render(),'text/plain; version=0.0.4'); return
        # Never serve application sources, runtime feedback, or paths outside web root.
        target = pathlib.Path(self.translate_path(self.path)).resolve()
        if not target.is_relative_to(WEB_ROOT.resolve()) or any(part.startswith('.') for part in target.relative_to(WEB_ROOT.resolve()).parts):
            self.reply(404,{'error':'not_found'}); return
        super().do_GET()

    def do_POST(self):
        if not self.safe_origin():
            self.reply(403,{'error':'origin'}); return
        try:
            size = int(self.headers.get('Content-Length','0'))
            if not 0 < size <= 16000 or not self.headers.get('Content-Type','').startswith('application/json'):
                self.reply(400,{'error':'invalid_request'}); return
            data = json.loads(self.rfile.read(size))
            if not isinstance(data,dict):
                self.reply(400,{'error':'invalid_json'}); return
            path = urlparse(self.path).path
            if path == '/api/feedback':
                id = FEEDBACK.add(data)
                self.reply(201,{'id':id,'message':'Спасибо! Отзыв сохранён на локальном сервере.'}); return
            if path in ('/api/voice/key','/api/voice/check'):
                self.reply(410,{'error':'no_key_needed','message':'Гид теперь бесплатный. Ключи и платные подключения не используются.'}); return
            if path != '/api/voice':
                self.reply(404,{'error':'not_found'}); return
            text, speed = data.get('text'), data.get('speed',1.0)
            if not isinstance(text,str) or not 0 < len(text.strip()) <= 1600 or type(speed) not in (int,float) or not math.isfinite(speed) or not .85 <= speed <= 1.2:
                self.reply(400,{'error':'invalid_text','message':'Проверьте текст реплики и скорость речи.'}); return
            self.reply(200,STATE.audio(text,float(speed)),'audio/wav')
        except VoiceError as error:
            self.reply(429 if error.code in ('busy','rate_limit') else 503,{'error':error.code,'message':error.message})
        except (ValueError,TypeError,json.JSONDecodeError) as error:
            self.reply(400,{'error':'invalid_request','message':str(error) if isinstance(error,ValueError) and str(error).startswith('Проверьте') else 'Не удалось прочитать запрос.'})
        except (BrokenPipeError,ConnectionResetError):
            pass
        except sqlite3.Error:
            self.reply(503,{'error':'storage','message':'Не удалось сохранить отзыв. Попробуйте позже.'})

    def do_OPTIONS(self):
        self.reply(403,{'error':'cross_origin_not_allowed'})

    def log_message(self, fmt, *args):
        # Only path category and elapsed time. Never log text, GPS, bodies or keys.
        path = urlparse(self.path).path
        print(json.dumps({'event':'http','method':self.command,
              'route':path if path in ('/api/voice','/api/voice/status','/api/feedback','/healthz','/readyz','/metrics') else 'static',
              'elapsed_ms':round((time.monotonic()-self.request_started)*1000)},ensure_ascii=False),flush=True)


class QuietServer(ThreadingHTTPServer):
    request_queue_size = 64
    daemon_threads = True


if __name__ == '__main__':
    try:
        ENGINE.load()
        print(json.dumps({'event':'voice_ready','model':ENGINE.model,'version':VERSION}),flush=True)
    except Exception as error:
        print(json.dumps({'event':'voice_unavailable','type':type(error).__name__}),flush=True)
    QuietServer((HOST,PORT),Handler).serve_forever()
