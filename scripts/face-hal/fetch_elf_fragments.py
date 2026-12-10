#!/usr/bin/env python3
"""Retain bounded fragments from an already audited immutable public ELF.

The sparse reference is incomplete and must never be executed or installed.
Its holes are placeholders for bytes that were not downloaded.
"""

import argparse
import hashlib
import json
import re
import struct
import urllib.request
from pathlib import Path


MAX_TRANSFER = 256 * 1024
MAX_REQUEST = 96 * 1024
MAX_SOURCE = 16 * 1024 * 1024


def http_range(url, start, size, total):
    request = urllib.request.Request(url, headers={"User-Agent": "face-bounded-native-evidence", "Accept": "application/vnd.github.raw+json",
                                                   "Range": f"bytes={start}-{start + size - 1}"})
    with urllib.request.urlopen(request, timeout=30) as response:
        expected = f"bytes {start}-{start + size - 1}/{total}"
        if response.status != 206 or response.headers.get("Content-Range") != expected:
            raise ValueError("Server ignored or changed the bounded range; no body retained")
        content = response.read(size + 1)
    if len(content) != size:
        raise ValueError("Truncated or oversized range response")
    return content


class Reader:
    def __init__(self, source, fetch=http_range):
        if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", source["repository"]):
            raise ValueError("Invalid source repository")
        if not re.fullmatch(r"[a-f0-9]{40}", source["gitBlobSha"]):
            raise ValueError("Source must use an immutable Git blob SHA")
        if not 0 < source["bytes"] <= MAX_SOURCE:
            raise ValueError("Source outside the native inspection budget")
        self.source = source
        self.url = "https://api.github.com/repos/" + source["repository"] + "/git/blobs/" + source["gitBlobSha"]
        self.fetch = fetch
        self.chunks = []
        self.transferred = 0

    def read(self, start, size):
        if not isinstance(start, int) or not isinstance(size, int) or start < 0 or size <= 0 or size > MAX_REQUEST or start + size > self.source["bytes"]:
            raise ValueError("Range outside the bounded native input")
        for previous, content in self.chunks:
            if previous <= start and start + size <= previous + len(content):
                return content[start - previous:start - previous + size]
        if self.transferred + size > MAX_TRANSFER:
            raise ValueError("Total selected native evidence exceeds transfer budget")
        content = self.fetch(self.url, start, size, self.source["bytes"])
        if len(content) != size:
            raise ValueError("Range size mismatch")
        for previous, existing in self.chunks:
            begin, end = max(start, previous), min(start + size, previous + len(existing))
            if begin < end and content[begin - start:end - start] != existing[begin - previous:end - previous]:
                raise ValueError("Immutable source bytes changed between overlapping reads")
        self.chunks.append((start, content))
        self.transferred += len(content)
        return content


def cstring(table, offset):
    if not 0 <= offset < len(table):
        raise ValueError("Invalid ELF string offset")
    return table[offset:table.index(b"\0", offset)].decode("ascii")


def select(reader, names):
    header = reader.read(0, 64)
    if header[:6] != b"\x7fELF\x02\x01" or struct.unpack_from("<H", header, 18)[0] != 183:
        raise ValueError("Only little endian AArch64 ELF64 is supported")
    phoff = struct.unpack_from("<Q", header, 32)[0]
    shoff = struct.unpack_from("<Q", header, 40)[0]
    phsize, phcount, shsize, shcount, names_index = struct.unpack_from("<HHHHH", header, 54)
    if shsize != 64 or not 0 < shcount <= 128 or names_index >= shcount or phcount > 32:
        raise ValueError("Unsupported or oversized ELF header tables")
    if phcount:
        if phsize != 56:
            raise ValueError("Unexpected ELF program header size")
        reader.read(phoff, phsize * phcount)
    table = reader.read(shoff, shsize * shcount)
    sections = []
    for index in range(shcount):
        name, kind, flags, address, offset, size, link, info, alignment, entry_size = struct.unpack_from("<IIQQQQIIQQ", table, index * 64)
        sections.append({"nameIndex": name, "type": kind, "address": address, "offset": offset, "size": size,
                         "entrySize": entry_size, "link": link, "index": index, "flags": flags})
    strings_section = sections[names_index]
    strings = reader.read(strings_section["offset"], strings_section["size"])
    for section in sections:
        section["name"] = cstring(strings, section["nameIndex"])
    by_name = {s["name"]: s for s in sections}
    symbols_section = by_name[".dynsym"]
    if symbols_section["entrySize"] != 24 or symbols_section["link"] >= len(sections):
        raise ValueError("Unexpected ELF dynamic symbol table")
    names_section = sections[symbols_section["link"]]
    symbol_data = reader.read(symbols_section["offset"], symbols_section["size"])
    symbol_names = reader.read(names_section["offset"], names_section["size"])
    selected = []
    for offset in range(0, len(symbol_data), 24):
        name_index, info, other, section_index, value, size = struct.unpack_from("<IBBHQQ", symbol_data, offset)
        name = cstring(symbol_names, name_index)
        if name not in names:
            continue
        if info & 15 != 2 or not 0 < section_index < len(sections) or size <= 0:
            raise ValueError("Selected symbol is not a defined function")
        section = sections[section_index]
        relative = value - section["address"]
        if relative < 0 or relative + size > section["size"]:
            raise ValueError("Selected function exceeds its ELF section")
        content = reader.read(section["offset"] + relative, size)
        selected.append({"name": name, "address": hex(value), "bytes": size, "fileOffset": section["offset"] + relative,
                         "sha256": hashlib.sha256(content).hexdigest()})
    if set(names) != {s["name"] for s in selected}:
        raise ValueError("Some selected API functions were not found")
    for name in (".plt", ".rela.plt", ".dynamic"):
        if name in by_name and by_name[name]["size"]:
            section = by_name[name]
            reader.read(section["offset"], section["size"])
    return selected


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--audit", type=Path, required=True)
    parser.add_argument("--input-id", required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--symbol", action="append", required=True)
    args = parser.parse_args()
    audit_bytes = args.audit.read_bytes()
    audit = json.loads(audit_bytes)
    if not audit["inspectionComplete"]:
        raise ValueError("Expected a complete source audit")
    source = next(f for f in audit["files"] if f["id"] == args.input_id)
    if not re.fullmatch(r"[a-z0-9-]+", source["id"]):
        raise ValueError("Invalid evidence identifier")
    reader = Reader(source)
    selected = select(reader, args.symbol)
    args.output.mkdir(parents=True, exist_ok=True)
    reference = args.output / (source["id"] + ".INCOMPLETE-REFERENCE.elf")
    if reference.exists():
        raise ValueError("Evidence already exists; inspect before replacing")
    with reference.open("wb") as stream:
        stream.truncate(source["bytes"])
        for offset, content in reader.chunks:
            stream.seek(offset)
            stream.write(content)
    report = {"scope": "bounded-selected-native-functions-no-execution", "sourceRepository": source["repository"],
              "gitBlobSha": source["gitBlobSha"], "sourceBytes": source["bytes"], "sourceFullSha256FromRunnerAudit": source["sha256"],
              "sourceAuditSha256": hashlib.sha256(audit_bytes).hexdigest(), "transferredBytes": reader.transferred,
              "selectedSymbols": selected, "referenceFile": str(reference), "incompleteReference": True,
              "fullFileIndependentlyVerifiedLocally": False, "readyToInstall": False, "runtimeTested": False,
              "warning": "Sparse reference contains zero-filled holes for unretained bytes. Never execute, load or install it.",
              "ranges": [{"offset": o, "bytes": len(b), "sha256": hashlib.sha256(b).hexdigest()} for o, b in reader.chunks]}
    (args.output / (source["id"] + "-fragments.json")).write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps({"selectedFunctions": len(selected), "transferredBytes": reader.transferred, "incompleteReference": True}))


if __name__ == "__main__":
    main()
