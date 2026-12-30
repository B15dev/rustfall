import json, os, struct, sys, base64

def convert(gltf_path, out_path):
    d = os.path.dirname(gltf_path)
    with open(gltf_path) as f:
        j = json.load(f)
    bin_chunk = b''
    for i, b in enumerate(j.get('buffers', [])):
        uri = b.get('uri', '')
        if uri and not uri.startswith('data:'):
            with open(os.path.join(d, uri), 'rb') as fh:
                data = fh.read()
            if i == 0:
                bin_chunk = data
                del b['uri']
                b['byteLength'] = len(data)
    for img in j.get('images', []):
        uri = img.get('uri', '')
        if uri and not uri.startswith('data:'):
            p = os.path.join(d, uri)
            ext = os.path.splitext(p)[1].lower()
            mime = {'.png': 'image/png', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg'}.get(ext, 'image/png')
            with open(p, 'rb') as fh:
                img['uri'] = 'data:%s;base64,%s' % (mime, base64.b64encode(fh.read()).decode())
    js = json.dumps(j, separators=(',', ':')).encode()
    js += b' ' * ((4 - len(js) % 4) % 4)
    chunks = struct.pack('<I', len(js)) + b'JSON' + js
    if bin_chunk:
        pad = b'\x00' * ((4 - len(bin_chunk) % 4) % 4)
        chunks += struct.pack('<I', len(bin_chunk) + len(pad)) + b'BIN\x00' + bin_chunk + pad
    total = 12 + len(chunks)
    with open(out_path, 'wb') as f:
        f.write(struct.pack('<III', 0x46546C67, 2, total) + chunks)

if __name__ == '__main__':
    convert(sys.argv[1], sys.argv[2])
