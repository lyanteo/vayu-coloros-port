#!/usr/bin/env python3
"""Inspect BL/CP firmware on a runner using ranges, retaining JSON evidence only."""

import argparse
import hashlib
import io
import json
import os
import re
import shutil
import ssl
import struct
import subprocess
import tarfile
import tempfile
import urllib.request
import zipfile
from pathlib import Path, PurePosixPath


REPO = "lyanteo/vayu-coloros-port"
TERMS = ("sec_fr", "authhat", "haventkn", "keymaster", "keymint", "qkm", "skm", "faceta", "bta")


def certificate_metadata(payload):
    """Read embedded public X.509 certificates; no trust or runtime validation."""
    certificates, position = [], 0
    with tempfile.TemporaryDirectory() as temporary:
        candidate = Path(temporary) / "public-certificate.pem"
        while True:
            offset = payload.find(b"\x30\x82", position)
            if offset < 0:
                break
            position = offset + 2
            size = int.from_bytes(payload[offset + 2:offset + 4], "big") + 4
            if not 256 <= size <= 16384 or offset + size > len(payload):
                continue
            der = payload[offset:offset + size]
            candidate.write_text(ssl.DER_cert_to_PEM_cert(der))
            try:
                decoded = ssl._ssl._test_decode_cert(str(candidate))
            except (ssl.SSLError, ValueError):
                continue
            certificates.append({"offset": offset, "bytes": size,
                "sha256": hashlib.sha256(der).hexdigest(),
                "subject": [list(item) for row in decoded.get("subject", ()) for item in row],
                "issuer": [list(item) for row in decoded.get("issuer", ()) for item in row],
                "serialNumber": decoded.get("serialNumber")})
    return certificates


def http_range(part, start, end):
    request = urllib.request.Request(part["browser_download_url"], headers={
        "Range": f"bytes={start}-{end}", "Accept-Encoding": "identity",
        "User-Agent": "opencode-face-auth-audit"})
    with urllib.request.urlopen(request, timeout=60) as response:
        if response.status != 206:
            raise ValueError("Source host ignored byte range; full asset was not read")
        if response.headers.get("Content-Range") != f"bytes {start}-{end}/{part['size']}":
            raise ValueError("Source host returned an unexpected byte range")
        data = response.read(end - start + 2)
    if len(data) != end - start + 1:
        raise ValueError("Truncated source byte range")
    return data


class SplitRanges(io.RawIOBase):
    def __init__(self, parts, fetch=http_range, block_size=4 * 1024 * 1024):
        self.parts, self.fetch, self.block_size = parts, fetch, block_size
        self.length = sum(part["size"] for part in parts)
        self.position = self.transferred = 0
        self.cache_start, self.cache = -1, b""

    def readable(self):
        return True

    def seekable(self):
        return True

    def tell(self):
        return self.position

    def seek(self, offset, whence=io.SEEK_SET):
        base = {io.SEEK_SET: 0, io.SEEK_CUR: self.position, io.SEEK_END: self.length}.get(whence)
        if base is None or base + offset < 0:
            raise ValueError("Invalid source seek")
        self.position = base + offset
        return self.position

    def region(self, start, end):
        chunks, base = [], 0
        for part in self.parts:
            stop = base + part["size"]
            if start < stop and end > base:
                first, last = max(start, base) - base, min(end, stop) - base - 1
                data = self.fetch(part, first, last)
                if len(data) != last - first + 1:
                    raise ValueError("Truncated source part")
                self.transferred += len(data)
                chunks.append(data)
            base = stop
        return b"".join(chunks)

    def read(self, size=-1):
        size = max(0, self.length - self.position) if size < 0 else size
        if size > 8 * 1024 * 1024:
            raise ValueError("Read exceeds narrow streaming budget")
        remaining, chunks = min(size, max(0, self.length - self.position)), []
        while remaining:
            start = self.position // self.block_size * self.block_size
            if self.cache_start != start:
                self.cache = self.region(start, min(start + self.block_size, self.length))
                self.cache_start = start
            offset = self.position - start
            amount = min(remaining, len(self.cache) - offset)
            if amount <= 0:
                raise ValueError("Source reader made no progress")
            chunks.append(self.cache[offset:offset + amount])
            self.position += amount
            remaining -= amount
        return b"".join(chunks)


def complete_free_fat_tail(image):
    """Restore omitted free FAT16 clusters only after checking all FAT copies."""
    size = image.stat().st_size
    with image.open("rb") as source:
        header = source.read(512)
        if len(header) < 64 or header[54:62] != b"FAT16   ":
            return image, None
        sector = struct.unpack_from("<H", header, 11)[0]
        cluster_sectors = header[13]
        reserved = struct.unpack_from("<H", header, 14)[0]
        copies = header[16]
        root_entries = struct.unpack_from("<H", header, 17)[0]
        total = struct.unpack_from("<H", header, 19)[0] or struct.unpack_from("<I", header, 32)[0]
        fat_sectors = struct.unpack_from("<H", header, 22)[0]
        if sector not in (512, 1024, 2048, 4096) or not cluster_sectors or cluster_sectors & (cluster_sectors - 1):
            raise ValueError("Invalid FAT16 geometry")
        logical = sector * total
        if size >= logical:
            return image, None
        if logical > 512 * 1024 * 1024 or not reserved or copies not in (1, 2) or not fat_sectors or not root_entries:
            raise ValueError("Truncated FAT16 image exceeds reconstruction scope")
        root_sectors = (root_entries * 32 + sector - 1) // sector
        data_start = (reserved + copies * fat_sectors + root_sectors) * sector
        cluster_bytes = cluster_sectors * sector
        clusters = (logical - data_start) // cluster_bytes
        if not 4085 <= clusters < 65525 or data_start > size:
            raise ValueError("Unsupported or truncated FAT16 directory region")
        fats = []
        for index in range(copies):
            source.seek((reserved + index * fat_sectors) * sector)
            table = source.read(fat_sectors * sector)
            if len(table) != fat_sectors * sector or len(table) < (clusters + 2) * 2:
                raise ValueError("Truncated FAT16 allocation table")
            fats.append(table)
        if any(table != fats[0] for table in fats[1:]):
            raise ValueError("FAT16 allocation table copies disagree")
        entries = struct.unpack_from(f"<{clusters + 2}H", fats[0])
        allocated = [index for index in range(2, clusters + 2) if entries[index] != 0]
        highest = max(allocated, default=1)
        allocated_end = data_start + max(0, highest - 1) * cluster_bytes
        if allocated_end > size:
            raise ValueError("Truncated FAT16 image omits allocated cluster data")
        for index in allocated:
            target = entries[index]
            if 2 <= target < 0xfff0 and (target >= len(entries) or entries[target] == 0):
                raise ValueError("FAT16 chain references an invalid or free cluster")
    normalized = image.with_name(image.name + ".complete-fat")
    shutil.copyfile(image, normalized)
    with normalized.open("r+b") as destination:
        destination.truncate(logical)
    return normalized, {"originalBytes": size, "logicalBytes": logical, "paddedBytes": logical - size,
                        "highestAllocatedCluster": highest, "allocatedDataEnd": allocated_end,
                        "allocationTableCopiesChecked": copies, "missingTailContainsOnlyFreeClusters": True}


def image_inventory(image):
    original = image
    with image.open("rb") as source:
        sparse = source.read(4) == b"\x3a\xff\x26\xed"
    if sparse:
        decoded = image.with_name(image.name + ".raw")
        subprocess.run(["simg2img", str(image), str(decoded)], capture_output=True, check=True)
        image = decoded
    image, fat_tail = complete_free_fat_tail(image)
    result = subprocess.run(["7z", "l", "-slt", str(image)], capture_output=True, text=True, check=True)
    if "----------\n" not in result.stdout:
        raise ValueError("Firmware filesystem listing is incomplete")
    listing = result.stdout.split("----------\n", 1)[1]
    entries = []
    for block in listing.split("\n\n"):
        fields = dict(line.split(" = ", 1) for line in block.splitlines() if " = " in line)
        if "Path" in fields:
            entries.append(fields)
    if not entries:
        raise ValueError("Firmware filesystem listing contains no entries")
    matches = []
    for fields in entries:
        name = fields["Path"]
        if fields.get("Folder") == "+" or not any(term in PurePosixPath(name).name.lower() for term in TERMS):
            continue
        size = int(fields["Size"])
        if size > 4 * 1024 * 1024:
            raise ValueError("Selected firmware file exceeds hash budget")
        payload = subprocess.run(["7z", "x", "-so", str(image), name], capture_output=True, check=True).stdout
        if len(payload) != size:
            raise ValueError("Selected firmware file size mismatch")
        matches.append({"path": name, "bytes": size, "sha256": hashlib.sha256(payload).hexdigest(),
                        "publicCertificates": certificate_metadata(payload)})
    return {"image": original.name, "androidSparseConverted": sparse, "fatFreeTailReconstruction": fat_tail,
            "sha256": hashlib.sha256(image.read_bytes()).hexdigest(),
            "complete": True, "scannedEntries": len(entries),
            "paths": [entry["Path"] for entry in entries], "matches": matches}


def scan_tar(archive, member, role, workspace):
    report = {"role": role, "zipMember": member.filename, "zipCRC": f"{member.CRC:08x}",
              "members": [], "images": [], "zipCRCVerified": False}
    with archive.open(member) as stream:
        with tarfile.open(fileobj=stream, mode="r|") as donor:
            for item in donor:
                logical = PurePosixPath(item.name)
                if logical.is_absolute() or ".." in logical.parts:
                    raise ValueError("Unsafe firmware archive member")
                report["members"].append({"path": item.name, "bytes": item.size, "regular": item.isfile()})
                name = logical.name.removesuffix(".lz4")
                if name not in ("modem.bin", "NON-HLOS.bin", "dspso.bin", "dsp.img", "dsp.bin"):
                    continue
                if not item.isfile() or item.size > 256 * 1024 * 1024:
                    raise ValueError("Invalid firmware filesystem member")
                directory = workspace / role
                directory.mkdir(parents=True, exist_ok=True)
                image = directory / logical.name
                with donor.extractfile(item) as content, image.open("wb") as destination:
                    shutil.copyfileobj(content, destination, length=1024 * 1024)
                if image.suffix == ".lz4":
                    decoded = image.with_suffix("")
                    subprocess.run(["lz4", "-d", "-q", str(image), str(decoded)], check=True)
                    image = decoded
                if image.stat().st_size > 512 * 1024 * 1024:
                    raise ValueError("Decoded firmware filesystem exceeds budget")
                try:
                    inventory = image_inventory(image)
                except (subprocess.CalledProcessError, ValueError) as error:
                    with image.open("rb") as content:
                        header = content.read(128)
                    inventory = {"image": image.name, "complete": False, "matches": [],
                                 "error": str(error), "headerHex": header.hex(), "bytes": image.stat().st_size}
                    if isinstance(error, subprocess.CalledProcessError):
                        for field in ("stdout", "stderr"):
                            value = getattr(error, field, None)
                            if value:
                                inventory[field] = (value.decode("utf8", "replace") if isinstance(value, bytes) else value)[-2048:]
                report["images"].append(inventory)
        # Tar ends before the ZIP member's MD5 trailer. Drain it to check ZIP CRC.
        while stream.read(1024 * 1024):
            pass
    report["zipCRCVerified"] = True
    return report


def inspect(parts, workspace, fetch=http_range, block_size=4 * 1024 * 1024):
    reader = SplitRanges(parts, fetch, block_size)
    report = {"scope": "offline-runner-BL-CP-filesystem-audit", "archives": [],
              "fullFirmwareMd5Verified": False, "fullPartSha256Verified": False,
              "runtimeTested": False, "readyToInstall": False}
    with zipfile.ZipFile(reader) as archive:
        for role in ("BL", "CP"):
            members = [item for item in archive.infolist()
                       if re.fullmatch(role + r"_[^/]+[.]tar(?:[.]md5)?", item.filename)]
            if len(members) != 1:
                raise ValueError("Expected exactly one " + role + " firmware archive")
            report["archives"].append(scan_tar(archive, members[0], role, workspace))
    if not any(entry["images"] for entry in report["archives"]):
        raise ValueError("No firmware filesystem was inspected")
    complete = all(image.get("complete") is True for source in report["archives"] for image in source["images"])
    report.update(transferredBytes=reader.transferred, fullFirmwareBytes=reader.length,
                  inspectionComplete=complete)
    return report


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tag", required=True)
    parser.add_argument("--workspace", type=Path, required=True)
    options = parser.parse_args()
    headers = {"User-Agent": "opencode-face-auth-audit", "Accept": "application/vnd.github+json"}
    if os.environ.get("GH_TOKEN"):
        headers["Authorization"] = "Bearer " + os.environ["GH_TOKEN"]
    request = urllib.request.Request(f"https://api.github.com/repos/{REPO}/releases/tags/{options.tag}", headers=headers)
    with urllib.request.urlopen(request, timeout=45) as response:
        release = json.load(response)
    parts = sorted((asset for asset in release["assets"] if re.fullmatch(r"fw[.]zip[.]part[0-9]+", asset["name"])),
                   key=lambda asset: int(asset["name"].split("part")[-1]))
    if not parts or [int(part["name"].split("part")[-1]) for part in parts] != list(range(len(parts))):
        raise SystemExit("Source ZIP part sequence is incomplete")
    report = inspect(parts, options.workspace)
    report.update(repository=REPO, sourceTag=options.tag, sourceReleaseID=release["id"],
                  sourceParts=[{key: part.get(key) for key in ("name", "size", "digest")} for part in parts])
    options.workspace.mkdir(parents=True, exist_ok=True)
    (options.workspace / "face-auth-audit.json").write_text(json.dumps(report, indent=2) + "\n")
    print("Firmware inspection complete:", report["inspectionComplete"], "; transferred", report["transferredBytes"], "bytes")
    for source in report["archives"]:
        for image in source["images"]:
            print(source["role"], image["image"], "entries", image.get("scannedEntries"), "auth files", len(image["matches"]))
    if not report["inspectionComplete"]:
        raise SystemExit("Firmware filesystem inspection incomplete; read retained report")
