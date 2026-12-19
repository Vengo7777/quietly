"""Versioned local delivery, manifest validation, atomic activation and rollback."""
import argparse,hashlib,json,os,pathlib,re,shutil,sys,tempfile
ROOT=pathlib.Path(__file__).resolve().parents[1]

def digest(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def validate(directory):
    manifest=json.loads((directory/'release.json').read_text())
    if not manifest.get('files') or 'web/main.dart.js' not in manifest['files']:raise ValueError('Incomplete release manifest')
    for name,sha in manifest['files'].items():
        target=(directory/name).resolve()
        if not target.is_relative_to(directory.resolve()) or digest(target)!=sha:raise ValueError('Release integrity failed')
    return manifest

def activate(directory,runtime):
    validate(directory);runtime.mkdir(parents=True,exist_ok=True)
    current=runtime/'current';previous=runtime/'previous'
    if current.is_symlink():
        temp=runtime/'previous.next';temp.unlink(missing_ok=True);temp.symlink_to(current.resolve(),target_is_directory=True);os.replace(temp,previous)
    temp=runtime/'current.next';temp.unlink(missing_ok=True);temp.symlink_to(directory.resolve()/'web',target_is_directory=True);os.replace(temp,current)

def publish(source,version,releases,runtime,checks):
    if not re.fullmatch(r'v\d+\.\d+\.\d+(?:-rc\.\d+)?',version):raise ValueError('Invalid release version')
    if not checks or not all(item.get('passed') for item in checks):raise ValueError('Failed or missing quality gate')
    required={'analyze','flutter_tests','database','server_tests','real_voice','web_build'}
    if not required.issubset({item.get('stage') for item in checks}):raise ValueError('Incomplete quality gate')
    if not (source/'main.dart.js').exists():raise ValueError('No web build')
    releases.mkdir(parents=True,exist_ok=True);target=releases/version
    if target.exists():raise ValueError('Release version already exists; choose a new version')
    with tempfile.TemporaryDirectory(prefix='.release-',dir=releases) as work:
        staged=pathlib.Path(work);shutil.copytree(source,staged/'web')
        files={str(p.relative_to(staged)):digest(p) for p in (staged/'web').rglob('*') if p.is_file()}
        (staged/'release.json').write_text(json.dumps({'version':version,'files':files,'checks':checks},indent=2))
        validate(staged);shutil.copytree(staged,target)
    activate(target,runtime);return target

def rollback(runtime):
    previous=runtime/'previous'
    if not previous.is_symlink():raise ValueError('No previous release')
    web=previous.resolve();release=web.parent
    validate(release);activate(release,runtime);return release

if __name__=='__main__':
    parser=argparse.ArgumentParser();parser.add_argument('action',choices=['publish','rollback']);parser.add_argument('--version',default='v'+re.search(r'version: ([0-9.]+)',(ROOT/'pubspec.yaml').read_text())[1]);args=parser.parse_args()
    try:
        if args.action=='rollback':result=rollback(ROOT/'.runtime')
        else:result=publish(ROOT/'build/web',args.version,ROOT/'releases',ROOT/'.runtime',json.loads((ROOT/'qa/checks.json').read_text()))
        print('Activated',result.name)
    except (ValueError,OSError) as error:raise SystemExit(str(error))
