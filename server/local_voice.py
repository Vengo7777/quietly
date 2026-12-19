"""Local neural speech only: no keys, cloud requests, or interpreted markup."""
import hashlib
import html
import io
import json
import pathlib
import re
import sys
import threading
import wave

ROOT = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT / '.voice_deps'))


def normalize_speech(text):
    text = html.unescape(text)
    text = re.sub(r'```[\s\S]*?```', '', text)
    text = re.sub(r'\[([^\]]+)\]\(https?://[^)]+\)', r'\1', text)
    text = re.sub(r'https?://\S+', '', text)
    text = re.sub(r'<[^>]*>|\[\[[\s\S]*?\]\]', ' ', text)
    text = re.sub(r'\[(?:pause|break|silence|speed|rate|voice|pitch|пауза)[^\]]*\]', ' ', text, flags=re.I)
    text = re.sub(r'^\s*(?:system|assistant|user|role|instructions|instruction|voice|speaker|model|event|type|ssml|команда|инструкция)\s*[:=].*$', '', text, flags=re.I | re.M)
    text = re.sub(r'\{[^{}]*\}', '', text)
    text = re.sub(r'[*_`#]|[→↗↘•·×]|[\x00-\x08\x0b-\x1f]', ' ', text)
    for raw, spoken in [('Surf Coffee', 'Сёрф Кофе'), ('Quietly', 'Куайтли'), ('Cosmic latte', 'Космик латте'), ('ABC Coffee Roasters', 'Эй би си кофе роастерс')]:
        text = re.sub(re.escape(raw), spoken, text, flags=re.I)
    text = re.sub(r'(?<=\d)\.(?=\d)', ',', text)
    text = re.sub(r'\bкм\b', 'километра', text)
    text = re.sub(r'\bмин\b\.?', 'минут', text)
    text = re.sub(r'(?<=\d)\s*м\b', ' метров', text)
    text = re.sub(r'\bул\.', 'улица', text)
    return re.sub(r'\s+', ' ', text).strip()


class LocalVoice:
    def __init__(self, models=None):
        self.models = pathlib.Path(models or ROOT / 'models')
        self.voice = None
        self.lock = threading.Lock()
        self.error = None
        self.model = 'ru_RU-denis-medium'

    def load(self):
        with self.lock:
            if self.voice is not None:
                return
            manifest = json.loads((self.models / 'manifest.json').read_text())
            for name, digest in manifest['files'].items():
                path = (self.models / name).resolve()
                if path.parent != self.models.resolve() or hashlib.sha256(path.read_bytes()).hexdigest() != digest:
                    raise RuntimeError('Model checksum mismatch')
            import onnxruntime
            onnxruntime.disable_telemetry_events()
            from piper_tts import PiperVoice
            self.voice = PiperVoice.load(self.models / (self.model + '.onnx'))

    def synthesize(self, text, speed=1.0):
        text = normalize_speech(text)
        if not text:
            raise ValueError('Нет текста для озвучки.')
        if not .85 <= speed <= 1.2:
            raise ValueError('Недопустимая скорость речи.')
        self.load()
        from piper_tts import SynthesisConfig
        out = io.BytesIO()
        with self.lock:
            with wave.open(out, 'wb') as audio:
                self.voice.synthesize_wav(text, audio, syn_config=SynthesisConfig(
                    length_scale=1.02 / speed, noise_scale=.5, noise_w_scale=.333,
                    sentence_silence=.15, normalize_audio=True))
        return out.getvalue()
