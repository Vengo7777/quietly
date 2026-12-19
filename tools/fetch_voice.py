"""Download the pinned CC0 voice with integrity verification; no account or API key."""
import hashlib,json,pathlib,urllib.request,os
ROOT=pathlib.Path(__file__).resolve().parents[1]

def fetch():
    models=ROOT/'server/models';manifest=json.loads((models/'manifest.json').read_text())
    for name,digest in manifest['files'].items():
        target=models/name
        if target.exists() and hashlib.sha256(target.read_bytes()).hexdigest()==digest:continue
        url='https://huggingface.co/'+manifest['repository']+'/resolve/'+manifest['revision']+'/ru/ru_RU/denis/medium/'+name
        part=target.with_name(name+'.part');h=hashlib.sha256()
        with urllib.request.urlopen(url,timeout=60) as response,part.open('wb') as out:
            while chunk:=response.read(1024*1024):h.update(chunk);out.write(chunk)
        if h.hexdigest()!=digest:
            part.unlink(missing_ok=True);raise RuntimeError('Model checksum mismatch: '+name)
        os.replace(part,target)
    print('Voice model hashes verified')
if __name__=='__main__':fetch()
