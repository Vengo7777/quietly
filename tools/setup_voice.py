"""Run with Python 3.10+ to install a private, reproducible voice runtime."""
import pathlib,subprocess,sys
from fetch_voice import fetch
ROOT=pathlib.Path(__file__).resolve().parents[1]
if __name__=='__main__':
    if sys.version_info<(3,10):raise SystemExit('Python 3.10+ is required')
    subprocess.run([sys.executable,'-m','pip','install','--target',str(ROOT/'server/.voice_deps'),'-r',str(ROOT/'server/requirements.lock')],check=True)
    fetch();(ROOT/'server/.voice_python').write_text(sys.executable+'\n')
    print('Local free voice ready. Start python3 tools/preview.py')
