"""Start one real test session, leaving the decision exclusively to Relay's user."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import uuid

home = Path.home()
requests = home / 'Library/Application Support/Relay/Requests'
local_app = Path(__file__).resolve().parents[2] / 'Relay.app'
app = Path(os.environ.get('RELAY_APP', local_app if local_app.exists() else '/Applications/Relay.app'))
token = uuid.uuid4().hex[:10]
paths = [home / '.local/bin', Path('/opt/homebrew/bin'), Path('/usr/local/bin')]
paths += sorted((home / '.nvm/versions/node').glob('*/bin'), reverse=True)
os.environ['PATH'] = os.environ.get('PATH','') + ':' + ':'.join(map(str, paths))
arrived = threading.Event()
stop = threading.Event()


def watch(name):
    while not stop.wait(.2):
        for f in requests.glob('*.request'):
            try:
                d = json.loads(f.read_text())
            except (OSError, ValueError):
                continue
            if name in d.get('input', ''):
                print('Relay received the request. Open Professional (⌘2) → Inbox.\n'
                      'Check the filename and choose Allow once or Deny within 90 seconds.', flush=True)
                arrived.set()
                subprocess.run(['/usr/bin/open', str(app)], check=False)
                return


def claude(cwd, name):
    command = ['claude', '-p', '--permission-mode', 'manual', '--no-chrome',
               '--tools', 'Bash', '--settings', '{"permissions":{"ask":["Bash"]}}',
               '--name', 'Relay approval test', '--output-format', 'json', '--',
               'Use Bash exactly once for the harmless Relay permission test. Run only '
               '/usr/bin/touch ' + name + ' in the current directory. No retries. '
               'Report the decision in one line. The exact filename is ' + name]
    result = subprocess.run(command, cwd=cwd, capture_output=True, text=True, timeout=165)
    if result.returncode:
        raise RuntimeError('Claude Code was unable to finish. Check your CLI login and usage limits.')
    data = json.loads(result.stdout)
    if data.get('permission_denials'):
        print('Claude reported permission denied.')
    elif data.get('is_error'):
        print('Claude reported a session error.')


def codex(cwd, name):
    p = subprocess.Popen(['codex', 'app-server', '--stdio'], stdin=subprocess.PIPE,
                         stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, cwd=cwd)
    timeout = threading.Timer(180, p.terminate)
    timeout.start()

    def send(message):
        p.stdin.write(json.dumps(message) + '\n')
        p.stdin.flush()

    def event():
        line = p.stdout.readline()
        if not line:
            raise RuntimeError('Codex exited or timed out.')
        v = json.loads(line)
        method = v.get('method', '')
        if method and 'id' in v:
            if method.endswith('/requestApproval'):
                print('Native fallback reached. No approval was supplied.')
                send({'id':v['id'], 'result':{'decision':'decline'}})
            else:
                send({'id':v['id'], 'error':{'code':-32601, 'message':'Unsupported in test'}})
        args = v.get('params', {})
        if method=='hook/completed' and args.get('run', {}).get('eventName') == 'permissionRequest':
            print('Codex permission hook finished:', args['run'].get('status'), flush=True)
        if method=='item/completed' and args.get('item',{}).get('type')=='commandExecution':
            print('Command status:',args['item'].get('status'),flush=True)
        return v

    def call(i, method, params):
        send(dict(id=i, method=method, params=params))
        while True:
            v = event()
            if v.get('id')==i and 'method' not in v:
                if 'error' in v:
                    raise RuntimeError('Codex could not complete '+method)
                return v['result']

    try:
        call(1, 'initialize', dict(clientInfo=dict(name='relay_integration_check',
             title='Relay test', version='1.0'), capabilities=dict(experimentalApi=True)))
        send({'method':'initialized'})
        hooks = call(2, 'hooks/list', dict(cwds=[str(cwd)]))['data'][0]['hooks']
        cmd = "'" + str(app / 'Contents/MacOS/Relay') + "' --relay-hook codex"
        if not any(h.get('eventName')=='permissionRequest' and h.get('enabled') and
                   h.get('command')==cmd and h.get('trustStatus')=='trusted' for h in hooks):
            raise RuntimeError('Review the Relay permission hook in Codex /hooks.')
        models = call(3, 'model/list', {'limit':100})['data']
        model = next(m['model'] for m in models if m.get('isDefault'))
        thread = call(4, 'thread/start', dict(model=model, cwd=str(cwd), approvalPolicy='on-request',
                      approvalsReviewer='user', sandbox='read-only', ephemeral=False))
        prompt = ('Relay test. Make exactly one shell tool request in this directory for '
                  '/usr/bin/touch ' + name + ' with sandbox_permissions require_escalated and '
                  'justification "Relay test: create an empty marker in this disposable test directory?". '
                  'No prefix rule. Wait for the decision. For the functions.exec wrapper use '
                  'a 120000 ms yield. If a script cell is pending, use functions.wait on it '
                  'until it finishes. Do not retry or issue other commands. Report the decision briefly.')
        call(5,'turn/start',dict(threadId=thread['thread']['id'],input=[dict(type='text',text=prompt)]))
        while True:
            v = event()
            if v.get('method')=='turn/completed':
                print('Codex turn:',v['params']['turn']['status'])
                break
    finally:
        timeout.cancel()
        p.stdin.close()
        try:
            p.wait(timeout=5)
        except subprocess.TimeoutExpired:
            p.terminate()


def main():
    provider = sys.argv[1]
    if provider not in ('codex','claude') or not shutil.which(provider):
        raise RuntimeError('CLI unavailable. Check your PATH.')
    if not app.exists():
        raise RuntimeError('Set RELAY_APP to the installed Relay.app path.')
    subprocess.run(['/usr/bin/open',str(app)],check=True)
    for _ in range(30):
        try:
            if time.time() - (requests/'online').stat().st_mtime < 5:
                break
        except FileNotFoundError:
            pass
        time.sleep(.3)
    else:
        raise RuntimeError('Relay is not responding.')
    name = 'relay-' + provider + '-' + token + '.ok'
    print('Starting a real session. Only review this exact command:',flush=True)
    print('/usr/bin/touch ' + name, flush=True)
    with tempfile.TemporaryDirectory(prefix='relay-check-') as tmp:
        cwd = Path(tmp)
        threading.Thread(target=watch, args=(name,), daemon=True).start()
        try:
            (claude if provider=='claude' else codex)(cwd,name)
        finally:
            stop.set()
        if not arrived.is_set():
            print('No Relay prompt observed. Check provider settings or account access.')
            return 1
        if (cwd/name).exists():
            print('Verified creation of the temporary marker. The test folder will now be removed.')
        else:
            print('No file was created. This is expected for Deny or timeout.')
        return 0


if __name__ == '__main__':
    try:
        sys.exit(main())
    except Exception as e:
        print('Unable to finish the live check:', str(e)[:250])
        sys.exit(1)
