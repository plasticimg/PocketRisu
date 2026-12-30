#!/bin/bash
set -euo pipefail
umask 077
user=$(id -un)
[[ "$user" =~ ^[a-z_][a-z0-9_-]*$ && "$user" != root && "$HOME" == "/home/$user" ]]
state="$HOME/.pocketrisu-screen"
[[ ! -L "$state" ]]
mkdir -p "$state"
tmp=$(mktemp -d)
trap 'rm -f "$tmp/paired.py"; rmdir "$tmp"' EXIT
cat > "$tmp/paired.py" <<'PYTHON'
#!/usr/bin/python3
import os, sys, json, hashlib, zipfile, ctypes, shutil, tempfile, re, subprocess, fcntl
from pathlib import Path
from urllib.request import urlopen
from urllib.error import HTTPError

repo = 'plasticimg/PocketRisu'
state = Path.home()/'.pocketrisu-screen'
unit = 'pocketrisu.service'

def require(ok, msg):
    if not ok:
        raise RuntimeError(msg)

def service():
    def field(key):
        return subprocess.check_output(['systemctl','show',unit,'-p',key,'--value'], universal_newlines=True).strip()
    root = Path(field('WorkingDirectory'))
    require(root.is_absolute() and root.resolve()==root and root!=Path.home() and root!=Path('/') and root not in state.parents and state not in root.parents and state!=root, 'Unexpected service directory')
    import pwd
    require(os.getuid()!=0 and field('User')==pwd.getpwuid(os.getuid()).pw_name and root.stat().st_uid==os.getuid(), 'Run as the PocketRisu owner')
    require(field('ActiveState')=='active','PocketRisu is not active')
    return root

def version(root):
    require(not (root/'.update-tmp/in-progress').exists(), 'Official update in progress')
    for p in ('.portable','server/node/server.cjs','dist/index.html','package.json'):
        require((root/p).is_file() and (root/p).resolve()==root/p, 'Unexpected portable layout')
    pkg=json.loads((root/'package.json').read_text())
    v=pkg['version']
    require(pkg['name']=='pocketrisu' and re.fullmatch(r'\d+\.\d+\.\d+',v),'Unknown version')
    return v

def swap(a,b):
    lib=ctypes.CDLL(None,use_errno=True)
    if lib.renameat2(-100,os.fsencode(a),-100,os.fsencode(b),2):
        raise OSError(ctypes.get_errno(),'Atomic exchange failed')

def checksum(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

modules=('server.cjs','request-logs.cjs')
helper='paired.py'
def check_version(v):
    require(re.fullmatch(r'\d+\.\d+\.\d+',v),'Invalid version')

def download(v,tmp):
    check_version(v)
    tag='custom-v'+v+{'1.19.0':'-paired4','1.20.1':'-paired4'}.get(v,'-paired1')
    try:
        with urlopen('https://api.github.com/repos/'+repo+'/releases/tags/'+tag,timeout=20) as r:
            release=json.load(r)
    except HTTPError as e:
        if e.code==404: raise SystemExit(42)
        raise
    require(release['tag_name']==tag and not release['draft'] and not release['prerelease'],'Unexpected release')
    asset=next((a for a in release['assets'] if a['name']=='paired.zip'),None)
    if not asset: raise SystemExit(42)
    url='https://github.com/'+repo+'/releases/download/'+tag+'/paired.zip'
    require(asset['browser_download_url']==url and 0<asset['size']<200*1024**2,'Unexpected download')
    archive=tmp/'paired.zip'
    with urlopen(url,timeout=60) as r, archive.open('xb') as f:
        while True:
            data=r.read(1024*1024)
            if not data: break
            require(f.tell()+len(data)<=asset['size'],'Oversized archive')
            f.write(data)
    require(archive.stat().st_size==asset['size'] and 'sha256:'+checksum(archive)==asset['digest'],'Download checksum mismatch')
    unpack(v,tmp)

def unpack(v,tmp):
    dest=tmp/'paired'
    dest.mkdir()
    with zipfile.ZipFile(str(tmp/'paired.zip')) as z:
        files=z.infolist()
        require(len(files)<10000 and sum(i.file_size for i in files)<600*1024**2,'Unexpected size')
        allowed=set(modules+(helper,'version.txt','original.sha256'))
        for i in files:
            p=Path(i.filename)
            require(p.parts and (p.parts[0]=='dist' or i.filename in allowed) and '..' not in p.parts and '\\' not in i.filename and (i.external_attr>>16)&0o170000!=0o120000,'Unsafe asset')
            z.extract(i,str(dest))
    require((dest/'version.txt').read_text().strip()==v,'Wrong version')
    require((dest/'dist/index.html').stat().st_size>0 and any((dest/'dist/assets').glob('*.js')),'Incomplete dist')
    require(b"await paired('stage', sourceDir)" in (dest/'server.cjs').read_bytes(),'Missing paired updater')
    require(b'/api/request-logs/usage-backup' in (dest/'request-logs.cjs').read_bytes(),'Missing usage API')
    compile((dest/helper).read_bytes(),helper,'exec')
    (dest/'dist/.custom-version').write_text(v)
    (dest/'dist/.paired1').write_text(json.dumps({m:checksum(dest/m) for m in modules+(helper,)}))

def paths(root):
    return [root/'dist']+[root/'server/node'/m for m in modules]

def exchange(root,folder,restore=False):
    extra=root/'server/node'/helper
    src,dst=(extra,folder/helper) if restore else (folder/helper,extra)
    require(not dst.exists() and not dst.is_symlink(),'Unexpected helper')
    changed=[]
    os.rename(str(src),str(dst))
    try:
        for path in paths(root):
            swap(path,folder/path.name)
            changed.append(path)
    except BaseException:
        for path in reversed(changed): swap(path,folder/path.name)
        os.rename(str(dst),str(src))
        raise

def prepare(root,v,tmp,initial=False):
    check_version(v)
    pkg=json.loads((root/'package.json').read_text())
    require((root/'bin/node').is_file() and os.access(str(root/'bin/node'),os.X_OK),'Missing portable node')
    require(pkg['name']=='pocketrisu' and pkg['version']==v,'Official package version mismatch')
    folder=tmp/'paired'
    require((folder/'version.txt').read_text().strip()==v,'Wrong custom version')
    expected=(folder/'original.sha256').read_text().splitlines()
    require(len(expected)==2,'Invalid manifest')
    for path in paths(root):
        require(path.resolve()==path and path.exists(),'Unexpected path')
    for m,h in zip(modules,expected):
        path=root/'server/node'/m
        if initial and m=='request-logs.cjs' and (root/'dist/.usage2').is_file():
            require(checksum(path)==(root/'dist/.usage2').read_text(),'Modified usage module')
            path=state/('request-logs-'+v+'.original')
        require(checksum(path)==h,'Official module mismatch: '+m)
        subprocess.check_call([str((root if initial else Path.cwd())/'bin/node'),'--check',str(folder/m)])
    if initial:
        require(service()==root and version(root)==v,'App changed')
        backup=state/('before-paired-'+v)
        require(not backup.exists() and not backup.is_symlink(),'Existing backup retained')
        os.rename(str(folder),str(backup))
        folder=backup
    exchange(root,folder)

def install():
    root=service()
    v=version(root)
    require(not state.is_symlink() and state.stat().st_uid==os.getuid() and state.stat().st_dev==root.stat().st_dev,'Unexpected storage')
    with (state/'lock').open('a') as lock:
        fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
        marker=root/'dist/.paired1'
        if marker.exists():
            hashes=json.loads(marker.read_text())
            require(all(checksum(root/'server/node'/m)==hashes[m] for m in modules+(helper,)),'Modified paired server')
            if '--restore' in sys.argv:
                backup=state/('before-paired-'+v)
                require(backup.resolve()==backup and (backup/'dist/index.html').is_file(),'No pre-install backup for current version')
                exchange(root,backup,True)
                os.rename(str(backup),str(state/('disabled-paired-'+v+'-'+str(os.getpid()))))
                print('Restored pre-install files')
            elif '--refresh-screen' in sys.argv:
                require(v in ('1.19.0','1.20.1') and marker.resolve()==marker,'Unexpected screen version or path')
                with tempfile.TemporaryDirectory(dir=str(state)) as tmp:
                    download(v,Path(tmp))
                    screen=Path(tmp)/'paired/dist'
                    require(service()==root and version(root)==v,'App changed')
                    shutil.copyfile(marker,screen/'.paired1')
                    swap(root/'dist',screen)
                print('Screen updated '+v)
            else: print('Already paired '+v)
            return
        require('--refresh-screen' not in sys.argv,'No paired screen to refresh')
        require('--restore' not in sys.argv,'No paired install')
        require(shutil.disk_usage(str(state)).free>850*1024**2,'Insufficient disk space')
        with tempfile.TemporaryDirectory(dir=str(state)) as tmp:
            download(v,Path(tmp))
            prepare(root,v,Path(tmp),True)
        print('Paired update installed '+v)

if __name__=='__main__':
    if sys.argv[1]=='install': install()
    else:
        phase,v,tmp,source=sys.argv[1:]
        tmp=Path(tmp).resolve()
        if phase=='fetch': download(v,tmp)
        elif phase=='stage':
            root=Path(source).resolve()
            require(tmp/'extracted' in (root,*root.parents),'Unexpected staging path')
            prepare(root,v,tmp)
        else: raise ValueError('Unknown phase')
PYTHON
sudo -v
if systemctl cat pocketrisu-screen.timer >/dev/null 2>&1; then
    sudo systemctl disable --now pocketrisu-screen.timer
fi
if systemctl cat pocketrisu-screen.service >/dev/null 2>&1; then
    sudo systemctl stop pocketrisu-screen.service
fi
/usr/bin/python3 -I "$tmp/paired.py" install "$@" || {
    rc=$?
    if [[ $rc == 42 ]]; then echo 'Matching paired build is not available yet. No restart.'; fi
    exit "$rc"
}
install -m 600 "$tmp/paired.py" "$state/paired.py"
sudo systemctl restart pocketrisu.service
systemctl is-active pocketrisu.service
