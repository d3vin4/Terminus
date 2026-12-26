#!/usr/bin/env python3
"""Fetch only kernelcache from a remote IPSW via HTTP Range (no full 10GB download)."""
import argparse, io, struct, sys, urllib.request, zlib

def fetch_range(url, start, end):
    print(f"RANGE {start}-{end}", file=sys.stderr)
    req = urllib.request.Request(url, headers={"Range": f"bytes={start}-{end}"})
    with urllib.request.urlopen(req, timeout=60) as r:
        data = r.read()
    if len(data) != end - start + 1:
        raise IOError(f"short range: got {len(data)}, want {end - start + 1}")
    return data

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("url")
    ap.add_argument("-o", "--output", required=True)
    ap.add_argument("--match", default="kernelcache")
    args = ap.parse_args()

    req = urllib.request.Request(args.url, method="HEAD")
    total_size = int(urllib.request.urlopen(req, timeout=30).headers["Content-Length"])
    tail_start = max(0, total_size - 65536)
    tail = fetch_range(args.url, tail_start, total_size - 1)
    eocd = tail.rfind(b"PK\x05\x06")
    if eocd < 0: raise ValueError("no EOCD")
    head = tail
    base = tail_start
    cd_size, cd_off = struct.unpack_from("<II", head, eocd + 12)
    if cd_size == 0xffffffff or cd_off == 0xffffffff or cd_off > total_size:
        z64_loc = head.rfind(b"PK\x06\x07", 0, eocd)
        if z64_loc < 0: raise ValueError("zip64 locator not found")
        z64_off = struct.unpack_from("<Q", head, z64_loc + 8)[0]
        z64 = fetch_range(args.url, z64_off, z64_off + 56)
        cd_size, cd_off = struct.unpack_from("<QQ", z64, 40)
        print("zip64 cd", cd_off, cd_size, file=sys.stderr)
    cd = fetch_range(args.url, cd_off, cd_off + cd_size - 1)
    pos = 0; entry = None
    while pos + 46 <= len(cd):
        if cd[pos:pos+4] != b"PK\x01\x02": break
        method, _, _, crc, csize, usize, nlen, elen, clen, _, _, _, lho = struct.unpack_from("<HHHIIIHHHHHII", cd, pos + 10)
        name = cd[pos+46:pos+46+nlen].decode("utf-8", "replace")
        extra = cd[pos+46+nlen:pos+46+nlen+elen]
        pos += 46 + nlen + elen + clen
        if args.match in name.lower():
            if lho == 0xffffffff or csize == 0xffffffff:
                ep = 0
                while ep + 4 <= len(extra):
                    hid, hsz = struct.unpack_from("<HH", extra, ep)
                    if hid == 1:
                        fp = ep + 4
                        if usize == 0xffffffff: fp += 8
                        if csize == 0xffffffff: csize = struct.unpack_from("<Q", extra, fp)[0]; fp += 8
                        if lho == 0xffffffff: lho = struct.unpack_from("<Q", extra, fp)[0]
                        break
                    ep += 4 + hsz
            print("found:", name, "method", method, "csize", csize, "usize", usize, "local", lho, file=sys.stderr)
            entry = (method, csize, usize, lho)
            break
    if not entry: raise ValueError("entry not found")
    method, csize, usize, lho = entry
    lh = fetch_range(args.url, lho, lho + 30)
    lnlen, lelen = struct.unpack_from("<HH", lh, 26)
    data_off = lho + 30 + lnlen + lelen
    raw = fetch_range(args.url, data_off, data_off + csize - 1)
    blob = zlib.decompress(raw, -15) if method == 8 else raw
    print("entry bytes:", len(blob), "magic:", blob[:8].hex(), file=sys.stderr)
    import lzfse
    if blob[:4] in (b"bvx2", b"bvx-", b"bvxn"):
        blob = lzfse.decompress(blob)
        print("lzfse decompressed:", len(blob), "magic:", blob[:8].hex(), file=sys.stderr)
    open(args.output, "wb").write(blob)
    print("wrote", args.output, len(blob), file=sys.stderr)

main()
