import pathlib,subprocess
root=pathlib.Path(__file__).resolve().parents[1]
hook=root/'.githooks/pre-commit'
hook.chmod(hook.stat().st_mode | 0o111)
subprocess.run(['git','config','core.hooksPath','.githooks'],cwd=root,check=True)
print('Local pre-commit quality gate enabled')
