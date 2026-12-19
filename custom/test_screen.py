import tempfile,zipfile,hashlib,json,os,sys
from pathlib import Path
import screen as s
with tempfile.TemporaryDirectory() as t:
    base=Path(t).resolve()
    root=base/'app'
    s.state=base/'state'
    s.state.mkdir()
    for d in ('dist','server/node','save','.update-tmp'): (root/d).mkdir(parents=True)
    for p in ('dist/index.html','server/node/server.cjs','.portable','save/db'): (root/p).write_text('original')
    z=Path(sys.argv[1])
    v=sys.argv[2]
    (root/'package.json').write_text(json.dumps(dict(name='pocketrisu',version=v)))
    digest='sha256:'+hashlib.sha256(z.read_bytes()).hexdigest()
    def reject(fn):
        try: fn()
        except RuntimeError: return
        raise AssertionError('must reject')
    reject(lambda:s.apply(root,v,z,'sha256:'+'0'*64))
    reject(lambda:s.apply(root,'0.0.0',z,digest))
    marker=root/'.update-tmp/in-progress'
    marker.touch()
    reject(lambda:s.version(root))
    marker.unlink()
    assert (root/'dist/index.html').read_text()=='original'
    s.apply(root,v,z,digest)
    assert (root/'dist/.custom-version').read_text()==v
    s.restore(root,v)
    assert (root/'dist/index.html').read_text()=='original'
    assert (root/'save/db').read_text()=='original'
    print('Apply, restore, version, checksum, update guard and data preservation passed')
