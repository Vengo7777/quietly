"""Detached local preview. Only this project's owned process may be restarted."""
import argparse,json,os,pathlib,signal,subprocess,sys,tempfile,time,urllib.request,urllib.error,uuid
ROOT=pathlib.Path(__file__).resolve().parents[1];RUNTIME=ROOT/'.runtime'
PORT_FILE=RUNTIME/'preview-port'
PORT=int(PORT_FILE.read_text()) if PORT_FILE.exists() else 8877
URL='http://127.0.0.1:'+str(PORT)+'/api/voice/status'

def status():
 try:
  with urllib.request.urlopen(URL,timeout=2) as response:return json.load(response)
 except (OSError,ValueError,urllib.error.URLError):return None

def stop_owned():
 pidfile=RUNTIME/'server.pid'
 if not pidfile.exists():raise SystemExit('Existing preview has no owned PID file; stop its process explicitly first.')
 pid=int(pidfile.read_text());instance=json.loads((RUNTIME/'server-instance.json').read_text())
 current=status()
 if not current or current.get('instance_id') != instance.get('instance_id') or instance.get('pid') != pid:raise SystemExit('Server identity does not match; restart refused.')
 try:os.kill(pid,signal.SIGTERM)
 except PermissionError:raise SystemExit("The OS denied stopping this process. It remains running. Select a free port with --port or stop it manually.")
 for _ in range(30):
  if status() is None:break
  time.sleep(.1)
 pidfile.unlink(missing_ok=True)

if __name__=='__main__':
 parser=argparse.ArgumentParser();parser.add_argument('--restart',action='store_true');parser.add_argument('--port',type=int);args=parser.parse_args()
 if args.port is not None:
  if not 1024<=args.port<=65535:raise SystemExit('Invalid local port')
  PORT=args.port;URL='http://127.0.0.1:'+str(PORT)+'/api/voice/status'
 current=status()
 if current and args.restart:stop_owned();current=None
 if current:print('Quietly: http://127.0.0.1:'+str(PORT)+'/ (version '+current.get('version','unknown')+')')
 else:
  RUNTIME.mkdir(exist_ok=True)
  runtime_file=ROOT/'server/.voice_python';voice_python=runtime_file.read_text().strip() if runtime_file.exists() else sys.executable
  env=os.environ.copy();instance_id=str(uuid.uuid4());env['QUIET_INSTANCE_ID']=instance_id;env['QUIET_PORT']=str(PORT)
  if (RUNTIME/'current').exists():env['QUIET_WEB_ROOT']=str(RUNTIME/'current')
  log=open(RUNTIME/'server.log','ab',buffering=0)
  process=subprocess.Popen([voice_python,str(ROOT/'server/app.py')],cwd=ROOT,env=env,stdin=subprocess.DEVNULL,stdout=log,stderr=log,start_new_session=True)
  PORT_FILE.write_text(str(PORT))
  (RUNTIME/'server.pid').write_text(str(process.pid))
  (RUNTIME/'server-instance.json').write_text(json.dumps({'pid':process.pid,'instance_id':instance_id}))
  for _ in range(60):
   if status():print('Quietly: http://127.0.0.1:'+str(PORT)+'/');break
   if process.poll() is not None:raise SystemExit('Preview startup failed. See .runtime/server.log')
   time.sleep(.2)
  else:raise SystemExit('Preview has not answered yet. See .runtime/server.log')
