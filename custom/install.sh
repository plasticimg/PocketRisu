#!/bin/bash
set -euo pipefail
umask 077
user=$(id -un)
[[ "$user" =~ ^[a-z_][a-z0-9_-]*$ && "$user" != root && "$HOME" == "/home/$user" ]]
state="$HOME/.pocketrisu-screen"
[[ ! -L "$state" ]]
mkdir -p "$state"
tmp=$(mktemp -d)
trap 'rm -f "$tmp/screen.py" "$tmp/screen.service" "$tmp/screen.timer"; rmdir "$tmp"' EXIT
cat > "$tmp/screen.py" <<'PYTHON'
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

def apply(root,v,archive,digest):
    require(re.fullmatch('sha256:[0-9a-f]{64}',digest),'Missing SHA-256')
    h=hashlib.sha256()
    with archive.open('rb') as f:
        for data in iter(lambda:f.read(1024*1024),b''): h.update(data)
    require('sha256:'+h.hexdigest()==digest,'Download checksum mismatch')
    backup=state/('original-'+v)
    require(not backup.exists() and not backup.is_symlink(),'Existing backup retained')
    with zipfile.ZipFile(str(archive)) as z:
        require(z.read('version.txt').decode().strip()==v,'Wrong version')
        files=z.infolist()
        require(len(files)<10000 and sum(i.file_size for i in files)<600*1024**2,'Unexpected size')
        temp=Path(tempfile.mkdtemp(dir=str(state)))
        try:
            for i in files:
                if i.filename=='version.txt': continue
                p=Path(i.filename)
                require(p.parts and p.parts[0]=='dist' and '..' not in p.parts and '\\' not in i.filename and (i.external_attr>>16)&0o170000!=0o120000,'Unsafe asset')
                z.extract(i,str(temp))
            d=temp/'dist'
            require((d/'index.html').stat().st_size>0 and any((d/'assets').glob('*.js')),'Incomplete dist')
            (d/'.custom-version').write_text(v)
            require(version(root)==v and not (root/'dist/.custom-version').exists(),'App changed')
            os.rename(str(d),str(backup))
            swap(root/'dist',backup)
        finally:
            shutil.rmtree(str(temp))
    print('Applied PocketRisu custom '+v+'. Refresh the browser.')

def restore(root,v):
    backup=state/('original-'+v)
    require((root/'dist/.custom-version').read_text()==v and not backup.is_symlink() and (backup/'index.html').is_file() and not (backup/'.custom-version').exists(),'No matching original')
    require(version(root)==v,'App changed')
    swap(root/'dist',backup)
    os.rename(str(backup),str(state/('disabled-'+v+'-'+str(os.getpid()))))
    print('Restored official screen '+v)

def main():
    root=service()
    v=version(root)
    require(not state.is_symlink() and state.stat().st_uid==os.getuid() and state.stat().st_dev==root.stat().st_dev and hasattr(ctypes.CDLL(None),'renameat2'),'Unsupported storage or platform')
    with (state/'lock').open('a') as lock:
        fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
        if '--check' in sys.argv:
            print('Portable '+v+' active, service directory verified')
            return
        if '--restore' in sys.argv:
            if (root/'dist/.custom-version').exists(): restore(root,v)
            return
        if (root/'dist/.custom-version').exists():
            require((root/'dist/.custom-version').read_text()==v,'Unexpected custom version')
            print('Already applied '+v)
            return
        require(shutil.disk_usage(str(state)).free>850*1024**2,'Insufficient disk space')
        tag='custom-v'+v
        try:
            with urlopen('https://api.github.com/repos/'+repo+'/releases/tags/'+tag,timeout=20) as r:
                release=json.load(r)
        except HTTPError as e:
            if e.code!=404: raise
            print('Waiting for custom build '+v+'. Official screen unchanged.')
            return
        require(release['tag_name']==tag and not release['draft'] and not release['prerelease'],'Unexpected release')
        asset=next(a for a in release['assets'] if a['name']=='screen.zip')
        url='https://github.com/'+repo+'/releases/download/'+tag+'/screen.zip'
        require(asset['browser_download_url']==url and 0<asset['size']<200*1024**2,'Unexpected download')
        with tempfile.TemporaryDirectory(dir=str(state)) as tmp:
            archive=Path(tmp)/'screen.zip'
            with urlopen(url,timeout=60) as r, archive.open('wb') as f:
                while True:
                    data=r.read(1024*1024)
                    if not data: break
                    require(f.tell()+len(data)<=asset['size'],'Oversized archive')
                    f.write(data)
            require(archive.stat().st_size==asset['size'] and service()==root,'Incomplete download or service changed')
            apply(root,v,archive,asset['digest'])

if __name__=='__main__': main()
PYTHON
/usr/bin/python3 -I "$tmp/screen.py" --check
cat > "$tmp/screen.service" <<EOF
[Unit]
Description=Apply matching PocketRisu screen build
After=network-online.target pocketrisu.service

[Service]
Type=oneshot
User=$user
ExecStart=/usr/bin/python3 -I $state/screen.py
NoNewPrivileges=yes
PrivateTmp=yes
TimeoutStartSec=5min
EOF
cat > "$tmp/screen.timer" <<EOF
[Unit]
Description=Check PocketRisu screen version

[Timer]
OnBootSec=3min
OnUnitActiveSec=10min
AccuracySec=30s

[Install]
WantedBy=timers.target
EOF
sudo -v
install -m 600 "$tmp/screen.py" "$state/screen.py"
sudo install -m 644 "$tmp/screen.service" /etc/systemd/system/pocketrisu-screen.service
sudo install -m 644 "$tmp/screen.timer" /etc/systemd/system/pocketrisu-screen.timer
sudo systemctl daemon-reload
sudo systemctl enable --now pocketrisu-screen.timer
sudo systemctl start pocketrisu-screen.service
sudo journalctl -u pocketrisu-screen.service -n 5 --no-pager
