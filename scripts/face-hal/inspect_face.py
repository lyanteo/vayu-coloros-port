#!/usr/bin/env python3
"""Inspect Samsung Face inputs offline. Never load or execute their ELF files."""

import argparse
import gzip
import hashlib
import json
import lzma
import os
import re
import stat
import struct
import subprocess
import tempfile
import zipfile
from pathlib import Path, PurePosixPath


class AuditError(ValueError):
    pass


def sha(data):
    return hashlib.sha256(data).hexdigest()


def checked_path(name):
    path = PurePosixPath(name)
    if path.is_absolute() or ".." in path.parts or "\0" in name:
        raise AuditError(f"Unsafe archive path: {name!r}")
    return Path(*[part for part in path.parts if part != "."])


def align(value, boundary):
    return (value + boundary - 1) // boundary * boundary


def vendor_fragments(raw):
    if len(raw) < 2112 or raw[:8] != b"VNDRBOOT":
        raise AuditError("Missing or truncated vendor_boot header")
    version, page, kernel_addr, ramdisk_addr, size = struct.unpack_from("<5I", raw, 8)
    header_size, dtb_size = struct.unpack_from("<2I", raw, 2096)
    if version not in (3, 4):
        raise AuditError(f"Unsupported vendor_boot version {version}")
    minimum = 2112 if version == 3 else 2128
    if page < 512 or page > 65536 or page & (page - 1):
        raise AuditError("Invalid vendor_boot page size")
    if header_size < minimum or header_size > len(raw):
        raise AuditError("Invalid vendor_boot header size")
    start = align(header_size, page)
    if start + size > len(raw):
        raise AuditError("Vendor ramdisk exceeds image bounds")
    report = {"version": version, "pageSize": page, "headerSize": header_size,
              "ramdiskBytes": size, "kernelAddr": kernel_addr, "ramdiskAddr": ramdisk_addr}
    if version == 3:
        return report, [("vendor-ramdisk", raw[start:start + size])]
    # v3 is 2112 bytes; the four additional v4 fields begin at offset 2112.
    table_size, count, entry_size, bootconfig_size = struct.unpack_from("<4I", raw, 2112)
    table_start = start + align(size, page) + align(dtb_size, page)
    if not count or count > 4096 or entry_size < 108 or table_size != count * entry_size:
        raise AuditError("Invalid vendor_boot v4 fragment table dimensions")
    if table_start + table_size > len(raw):
        raise AuditError("Vendor fragment table exceeds image bounds")
    result, occupied = [], []
    for index in range(count):
        offset = table_start + index * entry_size
        length, relative, kind = struct.unpack_from("<3I", raw, offset)
        name = raw[offset + 12:offset + 44].split(b"\0", 1)[0].decode("utf-8", "strict")
        if not name:
            name = f"fragment-{index}"
        checked_path(name)
        if "/" in name or "\\" in name:
            raise AuditError("Fragment name must be one path component")
        if length <= 0 or relative + length > size:
            raise AuditError("Fragment exceeds vendor ramdisk bounds")
        if any(relative < end and relative + length > begin for begin, end in occupied):
            raise AuditError("Overlapping vendor ramdisk fragments")
        occupied.append((relative, relative + length))
        result.append((f"{index}-{name}", raw[start + relative:start + relative + length]))
    report.update({"fragments": count, "bootconfigBytes": bootconfig_size})
    return report, result


def decompress(data):
    if data.startswith((b"070701", b"070702")):
        return data
    if data.startswith(b"\x1f\x8b"):
        return gzip.decompress(data)
    if data.startswith(b"\xfd7zXZ\0"):
        return lzma.decompress(data)
    if data[:4] in (b"\x04\x22\x4d\x18", b"\x02\x21\x4c\x18"):
        command = ["lz4", "-dc"]
    elif data.startswith(b"\x28\xb5\x2f\xfd"):
        command = ["zstd", "-dc"]
    else:
        raise AuditError(f"Unsupported ramdisk compression: {data[:8].hex()}")
    run = subprocess.run(command, input=data, capture_output=True, timeout=60)
    if run.returncode:
        raise AuditError(run.stderr.decode("utf-8", "replace")[:300])
    return run.stdout


def boot_fragments(raw):
    if len(raw) < 44 or raw[:8] != b"ANDROID!":
        raise AuditError("Missing or truncated boot header")
    version = struct.unpack_from("<I", raw, 40)[0]
    if version not in (3, 4):
        raise AuditError(f"Unsupported boot version {version}")
    minimum = 1580 if version == 3 else 1584
    if len(raw) < minimum:
        raise AuditError("Truncated boot header")
    kernel, size, os_version, header_size = struct.unpack_from("<4I", raw, 8)
    if header_size < minimum or header_size > 4096:
        raise AuditError("Invalid boot header size")
    start = 4096 + align(kernel, 4096)
    if start + size > len(raw):
        raise AuditError("Boot ramdisk exceeds image bounds")
    report = {"container": "boot", "version": version, "pageSize": 4096,
              "headerSize": header_size, "kernelBytes": kernel, "ramdiskBytes": size}
    return report, [("boot-ramdisk", raw[start:start + size])] if size else []


def cpio_entries(data):
    position, trailers = 0, 0
    while position < len(data):
        if data[position] == 0:
            position += 1
            continue
        origin = position
        if position + 110 > len(data) or data[position:position + 6] not in (b"070701", b"070702"):
            raise AuditError(f"Invalid CPIO header at byte {position}")
        try:
            fields = [int(data[position + 6 + i * 8:position + 14 + i * 8], 16) for i in range(13)]
        except ValueError as error:
            raise AuditError("Invalid CPIO numeric field") from error
        mode, size, name_size = fields[1], fields[6], fields[11]
        name_end = position + 110 + name_size
        if name_size < 1 or name_end > len(data) or data[name_end - 1] != 0:
            raise AuditError("Truncated CPIO filename")
        name = data[position + 110:name_end - 1].decode("utf-8", "strict")
        checked_path(name)
        data_start = origin + align(name_end - origin, 4)
        data_end = data_start + size
        if data_end > len(data):
            raise AuditError("Truncated CPIO content")
        payload = data[data_start:data_end]
        if data[origin:origin + 6] == b"070702" and sum(payload) & 0xFFFFFFFF != fields[12]:
            raise AuditError("CPIO checksum mismatch")
        if name == "TRAILER!!!":
            trailers += 1
        else:
            yield name, mode, payload
        position = origin + align(data_end - origin, 4)
    if trailers == 0:
        raise AuditError("Missing CPIO trailer")


def inspect_ramdisk(image, output):
    raw = image.read_bytes()
    report, fragments = boot_fragments(raw) if raw.startswith(b"ANDROID!") else vendor_fragments(raw)
    report.update({"imageSha256": sha(raw), "files": [], "errors": [], "decodedFragments": 0})
    for fragment, compressed in fragments:
        try:
            entries = list(cpio_entries(decompress(compressed)))
            report["decodedFragments"] += 1
            for name, mode, payload in entries:
                low = "/" + name.lower().removeprefix("./")
                if not stat.S_ISREG(mode) or not any(word in low for word in ("face", "biometric")):
                    continue
                if not any(part in low for part in ("/bin/", "/etc/init/", "/apex/")):
                    continue
                destination = output / "ramdisk-files" / fragment / checked_path(name)
                destination.parent.mkdir(parents=True, exist_ok=True)
                destination.write_bytes(payload)
                report["files"].append({"fragment": fragment, "path": name, "bytes": len(payload),
                                        "sha256": sha(payload), "mode": oct(mode)})
        except (AuditError, OSError, EOFError, ValueError) as error:
            report["errors"].append({"fragment": fragment, "error": str(error)})
    report["complete"] = not report["errors"] and report["decodedFragments"] == len(fragments)
    return report


def inspect_elf(path):
    data = path.read_bytes()
    if not data.startswith(b"\x7fELF"):
        return None
    needed = subprocess.run(["readelf", "-dW", str(path)], capture_output=True, text=True, timeout=30)
    symbols = subprocess.run(["readelf", "--dyn-syms", "--wide", str(path)],
                             capture_output=True, text=True, timeout=30)
    if needed.returncode or symbols.returncode:
        raise AuditError(f"Cannot inspect ELF {path.name}")
    imports, exports = [], []
    for line in symbols.stdout.splitlines():
        fields = line.split()
        if len(fields) >= 8 and fields[0].endswith(":") and fields[4] in ("GLOBAL", "WEAK"):
            record = {"name": fields[7], "binding": fields[4], "type": fields[3]}
            (imports if fields[6] == "UND" else exports).append(record)
    return {"class": data[4] * 32, "machine": struct.unpack_from("<H", data, 18)[0],
            "needed": re.findall(r"\(NEEDED\).*?\[(.*?)\]", needed.stdout),
            "soname": re.findall(r"\(SONAME\).*?\[(.*?)\]", needed.stdout),
            "imports": imports, "exports": exports}


def extract_apex_zip(apex, destination):
    manifest = {}
    with zipfile.ZipFile(apex) as archive:
        names = archive.namelist()
        if "apex_payload.img" not in names:
            raise AuditError("APEX payload image missing")
        for name in ("apex_manifest.json", "apex_manifest.pb", "apex_pubkey", "apex_payload.img"):
            if name not in names:
                continue
            checked_path(name)
            info = archive.getinfo(name)
            if info.file_size > 128 * 1024 * 1024:
                raise AuditError("Unexpectedly large APEX payload")
            data = archive.read(name)
            (destination / name).write_bytes(data)
            manifest[name] = {"bytes": len(data), "sha256": sha(data)}
            if name == "apex_manifest.json":
                manifest["metadata"] = json.loads(data)
    return manifest


def filesystem_entries(root):
    def walk_error(error):
        raise AuditError(f"Incomplete filesystem traversal: {error}") from error
    for directory, dirs, files in os.walk(root, followlinks=False, onerror=walk_error):
        for name in sorted([*dirs, *files]):
            yield Path(directory) / name


def inspect_apex(apex, output):
    report = {"input": apex.name, "sha256": sha(apex.read_bytes()), "files": [], "errors": [],
              "inspectionEuid": os.geteuid(), "traversalErrorsChecked": True,
              "deviceInstalled": False, "runtimeTested": False, "readyToInstall": False}
    with tempfile.TemporaryDirectory(prefix="face-apex-") as temp:
        root = Path(temp)
        report["container"] = extract_apex_zip(apex, root)
        image, mounted = root / "apex_payload.img", root / "mounted"
        mounted.mkdir()
        kind = subprocess.run(["file", "-b", str(image)], capture_output=True, text=True, check=True).stdout.strip()
        report["payloadType"] = kind
        options = ["-t", "erofs", "-o", "loop,ro"] if "EROFS" in kind.upper() else ["-o", "loop,ro,noload"]
        subprocess.run(["sudo", "mount", *options, str(image), str(mounted)], check=True, capture_output=True)
        try:
            total = 0
            for path in filesystem_entries(mounted):
                relative = path.relative_to(mounted).as_posix()
                checked_path(relative)
                metadata = path.lstat()
                if stat.S_ISLNK(metadata.st_mode):
                    report["files"].append({"path": relative, "symlink": path.readlink().as_posix()})
                    continue
                if not stat.S_ISREG(metadata.st_mode):
                    continue
                total += metadata.st_size
                if metadata.st_size > 16 * 1024 * 1024 or total > 32 * 1024 * 1024:
                    raise AuditError("APEX exceeds small audit budget")
                content = path.read_bytes()
                record = {"path": relative, "bytes": len(content), "sha256": sha(content),
                          "mode": oct(stat.S_IMODE(metadata.st_mode))}
                elf = inspect_elf(path)
                if elf:
                    record["elf"] = elf
                elif relative.endswith((".rc", ".xml", ".json")) and len(content) < 65536:
                    record["text"] = content.decode("utf-8", "replace")
                destination = output / "apex-files" / checked_path(relative)
                destination.parent.mkdir(parents=True, exist_ok=True)
                destination.write_bytes(content)
                report["files"].append(record)
        finally:
            subprocess.run(["sudo", "umount", str(mounted)], check=True, capture_output=True)
    report["inspectionComplete"] = True
    return report


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("kind", choices=("ramdisk", "boot", "apex"))
    parser.add_argument("input", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    report_path = args.output / f"face-{args.kind}-audit.json"
    try:
        function = inspect_apex if args.kind == "apex" else inspect_ramdisk
        report = function(args.input, args.output)
    except Exception as error:
        report = {"inspectionComplete": False, "errors": [str(error)], "readyToInstall": False}
        report_path.write_text(json.dumps(report, indent=2) + "\n")
        raise
    report_path.write_text(json.dumps(report, indent=2) + "\n")
    count = len(report.get("files", []))
    print(f"{args.kind}: {count} relevant files; report={report_path}")


if __name__ == "__main__":
    main()
