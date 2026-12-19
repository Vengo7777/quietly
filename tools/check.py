"""The same checks run locally and in GitHub Actions. Failed stages block release."""
import argparse,json,os,pathlib,shutil,subprocess,sys,time
ROOT=pathlib.Path(__file__).resolve().parents[1]

def main():
    parser=argparse.ArgumentParser();parser.add_argument('--build',action='store_true');parser.add_argument('--voice',action='store_true');args=parser.parse_args()
    flutter=os.environ.get('FLUTTER_BIN') or shutil.which('flutter')
    if not flutter and pathlib.Path('/tmp/quiet-sdk/flutter/bin/flutter').exists():flutter='/tmp/quiet-sdk/flutter/bin/flutter'
    if not flutter:raise SystemExit('Flutter 3.50.3 is required')
    dart=str(pathlib.Path(flutter).with_name('dart'))
    env=os.environ.copy();env.update(CI='true',DART_SUPPRESS_ANALYTICS='true',FLUTTER_SUPPRESS_ANALYTICS='true')
    if pathlib.Path('/tmp/quiet-pub-cache').exists():env.setdefault('PUB_CACHE','/tmp/quiet-pub-cache')
    env.setdefault('XDG_CONFIG_HOME',str(ROOT/'.runtime/flutter-config'));env.setdefault('ANALYZER_STATE_LOCATION_OVERRIDE',str(ROOT/'.runtime/analyzer'))
    steps=[('format',[dart,'format','--output=none','--set-exit-if-changed','lib','test']),('analyze',[flutter,'analyze','--no-pub']),('flutter_tests',[flutter,'test','--no-pub']),('database',[sys.executable,'tools/validate_database.py']),('server_tests',[sys.executable,'-m','unittest','discover','-s','server','-p','test_*.py'])]
    if args.voice:steps.append(('real_voice',[sys.executable,'tools/voice_smoke.py']))
    if args.build:steps.append(('web_build',[flutter,'build','web','--no-web-resources-cdn','--no-wasm-dry-run']))
    results=[];out=ROOT/'qa';out.mkdir(exist_ok=True)
    for name,command in steps:
        start=time.monotonic();run=subprocess.run(command,cwd=ROOT,env=env,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True)
        (out/(name+'.log')).write_text(run.stdout)
        results.append({'stage':name,'passed':run.returncode==0,'seconds':round(time.monotonic()-start,2)})
        print(name, 'PASS' if run.returncode==0 else 'FAIL',flush=True)
        (out/'checks.json').write_text(json.dumps(results,indent=2))
        if run.returncode:print(run.stdout[-5000:]);raise SystemExit(run.returncode)
    print('All checks passed')
if __name__=='__main__':main()
