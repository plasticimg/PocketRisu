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

    # Upgrade from the original screen-only timer without replacing its official backup.
    s.apply(root,v,z,digest)
    (s.state/('disabled-'+v+'-'+str(os.getpid()))).rename(base/'first-disabled')
    module=root/'server/node/request-logs.cjs'
    module.write_text('official')
    (root/'bin').mkdir()
    import shutil
    (root/'bin/node').symlink_to(shutil.which('node'))
    upgrade=base/'upgrade.zip'
    shutil.copyfile(z,upgrade)
    with zipfile.ZipFile(upgrade,'a') as out:
        out.writestr('original.sha256',s.checksum(module))
        out.write('official/server/node/request-logs.cjs','request-logs.cjs')
    digest='sha256:'+s.checksum(upgrade)
    module.write_text('unexpected')
    reject(lambda:s.apply(root,v,upgrade,digest))
    module.write_text('official')
    s.apply(root,v,upgrade,digest)
    assert (root/'dist/.usage2').read_text()==s.checksum(module)
    assert '/api/request-logs/usage-backup' in module.read_text()
    s.restore(root,v)
    assert module.read_text()=='official'
    assert (root/'dist/index.html').read_text()=='original'
    assert (root/'save/db').read_text()=='original'
    print('Usage upgrade, server hash check and rollback passed')
