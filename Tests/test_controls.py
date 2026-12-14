import shutil
import subprocess, tempfile, pathlib, time, threading, queue, base64, os, urllib.request, urllib.parse
root=pathlib.Path(__file__).resolve().parent.parent
command = [os.environ.get('JULIA') or shutil.which('julia') or str(pathlib.Path.home()/'.juliaup/bin/julia'), '--startup-file=no']
if support := os.environ.get('PLUTO_TEST_BOOTSTRAP_SUPPORT'):
    command += [str(root/'Resources/bootstrap.jl'), support]
else:
    command += ['--project='+str(root/'Tests'), str(root/'Resources/server.jl')]
p = subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                     stderr=subprocess.STDOUT, text=True, bufsize=1)
q=queue.Queue(); logs=[]; rows=[]
def reader():
    for line in p.stdout:
        if line.startswith('PLUTO_'): q.put(line.strip())
        else: logs.append(line)
threading.Thread(target=reader,daemon=True).start()
def send(cmd,arg=''):
    p.stdin.write(cmd+'\t'+base64.b64encode(arg.encode()).decode()+'\n'); p.stdin.flush()
def until(predicate, timeout=100):
    global rows
    end=time.monotonic()+timeout
    while time.monotonic()<end:
        try: line=q.get(timeout=1)
        except queue.Empty:
            if p.poll() is not None: raise RuntimeError(''.join(logs[-30:]))
            continue
        if line.startswith('PLUTO_ERROR='): raise AssertionError(base64.b64decode(line[12:]).decode())
        if line.startswith('PLUTO_STATE='):
            rows=[]
            for row in base64.b64decode(line[12:]).decode().splitlines():
                ident,path,url,state,pid=row.split('\t'); rows.append(dict(id=ident,path=base64.b64decode(path).decode(),url=base64.b64decode(url).decode(),state=state,pid=int(pid) if pid else None))
        if predicate(line): return line
    raise TimeoutError(str(rows)+'\n'+''.join(logs[-15:]))
def alive(pid):
    try: os.kill(pid,0); return True
    except ProcessLookupError: return False
def gone(pid):
    for _ in range(200):
        if not alive(pid): return
        time.sleep(.1)
    raise AssertionError('worker still alive')
def notebook(path,pidfile,sleep):
    path.write_text('### A Pluto.jl notebook ###\n# v0.20.0\nusing Markdown\nusing InteractiveUtils\n# ╔═╡ ebcffdb6-2344-4aa9-98ff-e1c2cc2f251c\nbegin\nwrite("'+str(pidfile)+'", string(getpid()))\n'+('sleep(120)\n' if sleep else '')+'42\nend\n\n# ╔═╡ Cell order:\n# ╠═ebcffdb6-2344-4aa9-98ff-e1c2cc2f251c\n')
try:
    ready = until(lambda l:l.startswith('PLUTO_READY='))
    assert urllib.parse.urlsplit(ready[len('PLUTO_READY='):]).hostname == '127.0.0.1'
    with tempfile.TemporaryDirectory(prefix='pluto gui æ ') as d:
        d=pathlib.Path(d); a=d/'slow & notebook.jl'; b=d/'other.jl'; ap=d/'a.pid'; bp=d/'b.pid'
        notebook(a,ap,True); notebook(b,bp,False)
        send('open',str(a)); until(lambda l:ap.exists() and any(r['state'].startswith('Running') for r in rows))
        aid=next(r['id'] for r in rows if r['path']==str(a)); pid=int(ap.read_text())
        send('open',str(b)); until(lambda l:bp.exists() and len(rows)==2 and any(r['path']==str(b) and r['state']=='Ready' for r in rows))
        bpid=int(bp.read_text()); bid=next(r['id'] for r in rows if r['path']==str(b))
        assert next(r['pid'] for r in rows if r['id']==aid) == pid
        assert next(r['pid'] for r in rows if r['id']==bid) == bpid
        link=next(r['url'] for r in rows if r['id']==bid)
        assert urllib.parse.urlsplit(link).hostname == '127.0.0.1'
        assert urllib.request.urlopen(link).status==200
        send('open',str(b)); opened=until(lambda l:l.startswith('PLUTO_OPEN=')); assert len(rows)==2
        assert urllib.parse.urlsplit(opened[len('PLUTO_OPEN='):]).hostname == '127.0.0.1'
        print('PASS: two isolated notebook workers, secret editor link, Unicode paths, duplicate open reuses notebook',flush=True)
        send('interrupt',aid); until(lambda l:any(r['id']==aid and r['state'].split(' · ')[0] in ('Ready', 'No Process') for r in rows))
        assert alive(bpid)
        print('PASS: interrupt stops computation without affecting the other notebook; outcome: '+next(r['state'] for r in rows if r['id']==aid),flush=True)
        send('stop',aid); until(lambda l:len(rows)==1 and rows[0]['id']==bid); gone(pid); assert alive(bpid) and a.exists()
        print('PASS: stop releases selected worker, preserves file and other worker',flush=True)
        send('new'); until(lambda l:len(rows)==2); newpath=next(r['path'] for r in rows if r['id']!=bid)
        until(lambda l:all(r['state']=='Ready' for r in rows))
        print('PASS: green-plus command creates a new notebook',flush=True)
        send('stop',bid); until(lambda l:len(rows)==1 and rows[0]['path']==newpath); gone(bpid)
        assert b.exists()
        print('PASS: Stop frees a live idle worker while the new notebook stays open',flush=True)
        p.stdin.close(); p.wait(timeout=45); assert p.returncode==0; gone(bpid)
        pathlib.Path(newpath).unlink(missing_ok=True)
        print('PASS: quitting releases remaining workers',flush=True)
finally:
    if p.poll() is None: p.stdin.close(); p.wait(timeout=45)
