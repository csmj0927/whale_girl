from pathlib import Path
import hashlib, json, sys, re
def require(test, msg):
    if not test:
        raise SystemExit(msg)
here=Path(__file__).resolve().parent
assets=here/'assets'
files={p.name:p for p in assets.iterdir()}
names={'full':'whale-girl-4.6.1-setup.exe','slim':'whale-girl-4.6.1-slim.exe'}
require(set(files)==set(names.values())|{'SHA256SUMS.txt','release-manifest.json'},'Unexpected assets')
def digest(p):
    with p.open("rb") as f:
        return hashlib.file_digest(f,'sha256').hexdigest()
hashes={name:digest(path) for name,path in files.items()}
sha_lines=files["SHA256SUMS.txt"].read_text("utf-8-sig").splitlines()
require(len(sha_lines)==2 and set(sha_lines)=={hashes[n]+'  '+n for n in names.values()},"SHA256SUMS mismatch")
m=json.loads(files["release-manifest.json"].read_text("utf-8-sig"))
old=json.loads((here.parent/'wg24/release-manifest.json').read_text("utf-8-sig"))
for k in ['latest','brand_latest','target']:
    require(m[k]=='4.6.1',k)
require(m['tag']=='windows-v4.6.1' and m['platform']=='windows' and m['channel']=='stable','platform/tag channel')
require(m['manifest_version']>old['manifest_version'] and m['epoch']==old['epoch'],'sequence or epoch')
require(not any(m[k] for k in ['force','force_from','force_versions','kill_below']), 'Unexpected force policy')
require(re.fullmatch(r'[a-fA-F0-9]{64}',m['runtime_id']),'runtime id')
require(m['release_notes'] and m['release_details'] and '拍一拍' in m['release_notes'] and '引用' in m['release_details'],'update notes')
require(files[names['full']].stat().st_size>files[names['slim']].stat().st_size>1000000,'size')
for kind,n in names.items():
    entry=m['packages'][kind]
    require(entry['name']==n and entry['sha256']==hashes[n] and entry['bytes']==files[n].stat().st_size,'package info: '+n)
    with files[n].open('rb') as f:
        require(f.read(2)==b'MZ','invalid PE')
    print(kind,n,entry['bytes'],hashes[n])
print('Manifest',m['manifest_version'],m['tag'],m['runtime_id'],'OK')
if len(sys.argv)>1:
    rel=json.loads((here/(sys.argv[1]+'.json')).read_text('utf-8-sig'))
    require(rel['author']['login']=='whalegirl12' and rel['tag_name']==m['tag'] and not rel['prerelease'],'release identity')
    require(rel['draft']==(sys.argv[1]=='draft'),'draft state')
    require(len(rel['assets'])==4 and {a['name'] for a in rel['assets']}==set(files),'remote assets')
    for a in rel['assets']:
        n=a['name']
        require(a['state']=='uploaded' and a['size']==files[n].stat().st_size and a['digest']=='sha256:'+hashes[n],n+' release asset mismatch')
    print('Verified',rel['html_url'],rel['id'],rel['author']['login'],'all four SHA-256 digests and sizes')
