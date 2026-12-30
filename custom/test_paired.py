import io, json, os, shutil, sys, tempfile
from pathlib import Path
import paired as p

archive=Path(sys.argv[1]).resolve()
v=sys.argv[2]
original=Path('original').resolve()
tag='custom-v'+v+{'1.19.0':'-paired4','1.20.1':'-paired5'}.get(v,'-paired1')
url='https://github.com/'+p.repo+'/releases/download/'+tag+'/paired.zip'
asset=dict(name='paired.zip',browser_download_url=url,size=archive.stat().st_size,digest='sha256:'+p.checksum(archive))
release=dict(tag_name=tag,draft=False,prerelease=False,assets=[asset])

def fixture(root):
    for d in ('dist','server/node','bin','save'): (root/d).mkdir(parents=True)
    for m in p.modules: shutil.copyfile(original/m,root/'server/node'/m)
    (root/'package.json').write_text(json.dumps(dict(name='pocketrisu',version=v)))
    (root/'dist/index.html').write_text('original')
    (root/'bin/node').symlink_to(shutil.which('node'))
    (root/'save/db').write_text('untouched')
    (root/'.portable').touch()

def reject(fn):
    try: fn()
    except RuntimeError: return
    raise AssertionError('expected rejection')

def missing(*args,**kwargs):
    raise p.HTTPError('url',404,'missing',None,None)

def mock(url_in,timeout):
    if url_in==url: return archive.open('rb')
    assert url_in.endswith('/releases/tags/'+tag)
    return io.BytesIO(json.dumps(release).encode())

with tempfile.TemporaryDirectory() as t:
    base=Path(t).resolve()
    import zipfile
    with zipfile.ZipFile(archive) as z:
        missing_markers = {b'x-risu-thoughts', b'nodeOnlyScanGreeting', b'contextStartId', b'autoTranslateNewOnly', b'customHTMLCSS'}
        for name in z.namelist():
            if name.startswith('dist/') and name.endswith('.js'):
                script = z.read(name)
                missing_markers = {key for key in missing_markers if key not in script}
        assert not missing_markers, missing_markers
    p.state=base/'state'
    p.state.mkdir()
    root=base/'live'
    fixture(root)
    p.service=lambda:root
    p.urlopen=missing
    try: p.download(v,base)
    except SystemExit as e: assert e.code==42
    else: raise AssertionError('missing release must defer')
    p.urlopen=mock
    digest=asset['digest']
    asset['digest']='sha256:'+'0'*64
    reject(lambda:p.download(v,base))
    assert not (base/'paired').exists()
    (base/'paired.zip').unlink()
    asset['digest']=digest
    p.download(v,base)
    source=base/'extracted'/'portable'
    fixture(source)
    cwd=os.getcwd()
    os.chdir(root)
    try:
        reject(lambda:p.prepare(source,'0.0.0',base))
        server=source/'server/node/server.cjs'
        server.write_text('changed')
        reject(lambda:p.prepare(source,v,base))
        assert (source/'dist/index.html').read_text()=='original'
        shutil.copyfile(original/'server.cjs',server)
        p.prepare(source,v,base)
        assert (source/'server/node/paired.py').is_file()
        assert (source/'dist/.paired1').is_file()
        code=server.read_text()
        assert code.index("await paired('fetch')") < code.index('fetch(assetInfo.url') < code.index("await paired('stage', sourceDir)") < code.index('stopTunnel();',code.index("app.post('/api/self-update'"))
        assert (root/'dist/index.html').read_text()=='original'
        assert (root/'save/db').read_text()=='untouched'
    finally: os.chdir(cwd)
    # Migration from both screen-only and usage2, then return to prior files.
    for old in ('screen','usage2'):
        (root/'dist/.custom-version').write_text(v)
        module=root/'server/node/request-logs.cjs'
        if old=='usage2':
            shutil.copyfile(module,p.state/('request-logs-'+v+'.original'))
            module.write_text('previous usage build')
            (root/'dist/.usage2').write_text(p.checksum(module))
        before=p.checksum(module)
        sys.argv=['paired.py','install']
        p.install()
        p.install()
        assert (root/'dist/.paired1').is_file()
        if v in ('1.19.0','1.20.1'):
            # A screen-only refresh must preserve the installed helper and its marker.
            installed = root/'server/node/paired.py'
            installed.write_text('# previous helper')
            marker = root/'dist/.paired1'
            prev = json.loads(marker.read_text())
            prev['paired.py'] = p.checksum(installed)
            marker.write_text(json.dumps(prev))
            (root/'dist/index.html').write_text('old screen')
            sys.argv.append('--refresh-screen')
            p.install()
            assert (root/'dist/index.html').read_text()!='old screen'
            assert json.loads(marker.read_text())==prev and p.checksum(installed)==prev['paired.py']
            sys.argv.pop()
        sys.argv.append('--restore')
        p.install()
        assert p.checksum(module)==before and (root/'save/db').read_text()=='untouched'
        (p.state/('disabled-paired-'+v+'-'+str(os.getpid()))).rename(base/old)
print('Missing release, checksum, version, module validation, staged update, migration and rollback passed')
