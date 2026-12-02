import os, shutil
import subprocess, urllib.request, urllib.parse, tempfile, pathlib, time, selectors
urllib.request.install_opener(urllib.request.build_opener(urllib.request.HTTPCookieProcessor()))
root=pathlib.Path(__file__).resolve().parent.parent
p=subprocess.Popen([os.environ.get('JULIA') or shutil.which('julia') or str(pathlib.Path.home()/'.juliaup/bin/julia'),'--startup-file=no','--project='+str(root/'Tests'),str(root/'Resources/server.jl')],stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
s=selectors.DefaultSelector(); s.register(p.stdout,selectors.EVENT_READ)
buf=b''; url=None; deadline=time.monotonic()+120
try:
    while time.monotonic()<deadline:
        if s.select(1):
            chunk=p.stdout.read1(65536)
            if not chunk: raise RuntimeError(buf.decode(errors='replace'))
            buf+=chunk
            for line in buf.decode(errors='replace').splitlines():
                if line.startswith('PLUTO_READY='): url=line[12:]; break
            if url: break
    assert url, buf.decode(errors='replace')
    assert urllib.request.urlopen(url, timeout=15).status==200
    with tempfile.TemporaryDirectory(prefix='pluto launcher test ') as d:
        notebook=pathlib.Path(d)/'test & unicode æ.jl'
        notebook.write_text('### A Pluto.jl notebook ###\n# v0.20.0\n\nusing Markdown\nusing InteractiveUtils\n\n# ╔═╡ ebcffdb6-2344-4aa9-98ff-e1c2cc2f251c\n1 + 1\n\n# ╔═╡ Cell order:\n# ╠═ebcffdb6-2344-4aa9-98ff-e1c2cc2f251c\n')
        parts=urllib.parse.urlsplit(url)
        query=urllib.parse.parse_qsl(parts.query)+[('path',str(notebook))]
        target=urllib.parse.urlunsplit((parts.scheme,parts.netloc,'/open',urllib.parse.urlencode(query),''))
        response=urllib.request.urlopen(target, timeout=90)
        assert response.status==200 and '/edit?' in response.url, response.url
        print('PASS: server startup, authenticated home, notebook path with spaces/Unicode/&, editor redirect', flush=True)
        p.stdin.close()
        p.wait(timeout=45)
        assert p.returncode==0, p.returncode
        print('PASS: graceful shutdown on launcher disconnect')
finally:
    if p.poll() is None: p.terminate(); p.wait(timeout=15)
