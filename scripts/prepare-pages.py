#!/usr/bin/env python3
"""Transport the current browser package in bounded, verified Pages files."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from web_artifacts import checked_web, file_record

ROOT = Path(__file__).resolve().parents[1]
LIMIT = 25 * 1024 * 1024
CHUNK_SIZE = 16 * 1024 * 1024

# The native factory receives the exact original bytes. The compiler's JS,
# Wasm and ZX image remain the release's own files; only the package transport
# changes. The wrapper rejects an HTML response from a missing Pages file.
LOADER = r'''import createNativeModule from './__CORE__';
const manifestName=__MANIFEST__;
const expectedManifest=__MANIFEST_HASH__;
const packageName=__DATA__;
const expectedSize=__SIZE__;
const expectedHash=__HASH__;
async function hash(bytes){return Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',bytes)),n=>n.toString(16).padStart(2,'0')).join('');}
async function read(name){
 const response=await fetch(new URL(name,import.meta.url));
 if(!response.ok || /text\/html/i.test(response.headers.get('Content-Type') || ''))throw Error('Missing game data: '+name);
 return response.arrayBuffer();
}
let loaded;
async function packageBytes(){
 const source=await read(manifestName);
 if(await hash(source)!==expectedManifest)throw Error('Damaged game data manifest');
 const manifest=JSON.parse(new TextDecoder().decode(source));
 if(manifest.format!==1 || manifest.size!==expectedSize || manifest.sha256!==expectedHash || !Array.isArray(manifest.chunks) || !manifest.chunks.length)throw Error('Invalid game data manifest');
 const data=new Uint8Array(expectedSize);let offset=0;
 for(let i=0;i<manifest.chunks.length;i++){
  const chunk=manifest.chunks[i];
  if(chunk.name!==packageName+'.part-'+String(i).padStart(4,'0') || !Number.isSafeInteger(chunk.size) || chunk.size<=0 || chunk.size>16777216 || offset+chunk.size>data.length || !/^[a-f0-9]{64}$/.test(chunk.sha256))throw Error('Invalid game data chunk');
  const bytes=await read(chunk.name);
  if(bytes.byteLength!==chunk.size || await hash(bytes)!==chunk.sha256)throw Error('Damaged game data chunk');
  data.set(new Uint8Array(bytes),offset);offset+=bytes.byteLength;
  dispatchEvent(new CustomEvent('shovey-load-progress',{detail:offset/data.length}));
 }
 if(offset!==data.length || await hash(data)!==expectedHash)throw Error('Damaged game data');
 return data.buffer;
}
export default async function(options={}){
 loaded ||= packageBytes();
 const data=await loaded;
 return createNativeModule({...options,getPreloadedPackage(name,size){
  if(new URL(name,import.meta.url).pathname.split('/').pop()!==packageName || size!==data.byteLength)throw Error('Unexpected game data package');
  return data;
 }});
}
'''


def prepare_pages(output, packaging_revision=None):
    output = Path(output)
    receipt = checked_web(output)
    if 'data_package' in receipt:
        # Repackaging an already verified artifact never compiles another game.
        return json.loads((output / receipt['data_package']).read_text())
    packages = [name for name in receipt['files'] if name.endswith('-native-module.data')]
    if len(packages) != 1:
        raise ValueError('Expected one current browser data package')
    name = packages[0]
    data = output / name
    module_name = name.removesuffix('.data') + '.mjs'
    core_name = name.removesuffix('.data') + '-core.mjs'
    if module_name not in receipt['files'] or core_name in receipt['files']:
        raise ValueError('Browser native factory differs')
    for path in output.rglob('*'):
        if path.is_file() and path != data and path.stat().st_size > LIMIT:
            raise ValueError(f'Pages file exceeds 25 MiB: {path}')
    size = data.stat().st_size
    if not size:
        raise ValueError('Empty game data')
    manifest = dict(format=1, size=size, sha256=receipt['files'][name]['sha256'], chunks=[])
    # Preflight all future paths before writing any chunk.
    names = [name + '.json', core_name] + [f'{name}.part-{i:04d}' for i in range((size + CHUNK_SIZE - 1) // CHUNK_SIZE)]
    if any((output / target).exists() for target in names):
        raise ValueError('Pages transport output already exists')
    with data.open('rb') as source:
        while block := source.read(CHUNK_SIZE):
            chunk = f'{name}.part-{len(manifest["chunks"]):04d}'
            (output / chunk).write_bytes(block)
            manifest['chunks'].append(dict(name=chunk, size=len(block), sha256=hashlib.sha256(block).hexdigest()))
    manifest_path = output / (name + '.json')
    manifest_path.write_text(json.dumps(manifest, indent=2) + '\n')
    module = output / module_name
    module.rename(output / core_name)
    loader = LOADER.replace('__CORE__', core_name)
    for key, value in dict(MANIFEST=name + '.json', MANIFEST_HASH=file_record(manifest_path)['sha256'], DATA=name,
                           SIZE=size, HASH=manifest['sha256']).items():
        loader = loader.replace('__' + key + '__', json.dumps(value))
    module.write_text(loader)
    data.unlink()
    receipt['source_revision'] = receipt.get('source_revision', receipt['revision'])
    receipt['packaging_revision'] = packaging_revision or subprocess.check_output(
        ['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip()
    receipt['data_package'] = manifest_path.name
    receipt['deployment_files'] = {path.relative_to(output).as_posix(): file_record(path)
                                   for path in sorted(output.rglob('*')) if path.is_file() and path.name != 'build.json'}
    (output / 'build.json').write_text(json.dumps(receipt, indent=2) + '\n')
    checked_web(output)
    return manifest


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    print(json.dumps(prepare_pages(args.output), indent=2))
