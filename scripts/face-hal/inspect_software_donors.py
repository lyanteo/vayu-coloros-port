#!/usr/bin/env python3
"""Inspect immutable public native blobs offline. Never execute donor code."""

import argparse
import base64
import hashlib
import json
import re
import subprocess
import time
import urllib.error
import urllib.request
from pathlib import Path


MAX_FILE = 16 * 1024 * 1024
MAX_REPORT = 2 * 1024 * 1024
INTEREST = re.compile(r"face|sec_?fr|auth|qsee|tee|trust|recogn|enroll|match|template|feature|hmackey|challenge|^FR_", re.I)
SENSITIVE_CALL = re.compile(r"QSEE|TEE_|TEEC_|mcOpen|mcNotify|mcWait|sec_?fr|FaceAuth|recogn|enroll|match|template|hmackey|dlopen|dlsym", re.I)


def validate_source(source):
    if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", source["repository"]):
        raise ValueError("Invalid public repository")
    if not re.fullmatch(r"[a-f0-9]{40}", source["gitBlobSha"]):
        raise ValueError("Expected immutable Git blob SHA")
    if not re.fullmatch(r"[a-z0-9-]+", source["id"]):
        raise ValueError("Invalid input identifier")
    if not 0 < source["bytes"] <= MAX_FILE:
        raise ValueError("Input exceeds native file budget")


def decode_blob(document, source):
    validate_source(source)
    if document.get("encoding") != "base64" or document.get("sha") != source["gitBlobSha"]:
        raise ValueError("Unexpected Git blob response")
    content = base64.b64decode("".join(document["content"].split()), validate=True)
    digest = hashlib.sha1(b"blob " + str(len(content)).encode() + b"\0" + content).hexdigest()
    if len(content) != source["bytes"] or digest != source["gitBlobSha"]:
        raise ValueError("Immutable Git blob integrity mismatch")
    if not content.startswith(b"\x7fELF"):
        raise ValueError("Selected native input is not ELF")
    return content


def download(source):
    validate_source(source)
    url = "https://api.github.com/repos/" + source["repository"] + "/git/blobs/" + source["gitBlobSha"]
    request = urllib.request.Request(url, headers={"Accept": "application/vnd.github+json", "User-Agent": "face-offline-software-audit"})
    for attempt in range(3):
        try:
            with urllib.request.urlopen(request, timeout=60) as response:
                body = response.read(MAX_FILE * 2 + 1)
            break
        except (urllib.error.URLError, TimeoutError, OSError):
            if attempt == 2:
                raise
            time.sleep(2 ** attempt)
    if len(body) > MAX_FILE * 2:
        raise ValueError("Git blob response exceeds budget")
    return decode_blob(json.loads(body), source)


def run(*arguments):
    return subprocess.run(arguments, check=True, capture_output=True, text=True, timeout=120).stdout


def parse_symbols(text):
    imports, exports = [], []
    for line in text.splitlines():
        fields = line.split()
        if len(fields) < 8 or not fields[0].endswith(":") or fields[4] not in ("GLOBAL", "WEAK"):
            continue
        record = {"name": fields[7], "binding": fields[4], "type": fields[3], "address": "0x" + fields[1]}
        (imports if fields[6] == "UND" else exports).append(record)
    return {"imports": imports, "exports": exports}


def summarize_calls(lines, limit=800):
    current = None
    result = []
    total = 0
    for line in lines:
        label = re.match(r"^([a-f0-9]+) <(.+)>:\s*$", line)
        if label:
            current = label.group(2)
            continue
        call = re.match(r"\s*([a-f0-9]+):\s+(?:[a-f0-9]{8}\s+)?(bl|b)\s+(0x[a-f0-9]+) <(.+)>", line)
        if not call or current is None or "@plt" in current:
            continue
        target = call.group(4)
        if not SENSITIVE_CALL.search(target):
            continue
        total += 1
        if len(result) < limit:
            result.append({"function": current, "address": "0x" + call.group(1), "instruction": call.group(2), "target": target})
    return {"calls": result, "matchedCalls": total, "callsTruncated": total > len(result)}


def inspect(path, source):
    data = path.read_bytes()
    symbols = parse_symbols(run("readelf", "--dyn-syms", "--wide", str(path)))
    dynamic = run("readelf", "-dW", str(path))
    public_strings = []
    string_count = 0
    for match in re.finditer(rb"[\x20-\x7e]{6,}", data):
        value = match.group().decode("ascii")
        if not INTEREST.search(value):
            continue
        string_count += 1
        if len(public_strings) < 400:
            public_strings.append({"fileOffset": hex(match.start()), "text": value[:360], "textTruncated": len(value) > 360})
    process = subprocess.Popen(["llvm-objdump", "-d", "--demangle", "--no-show-raw-insn", str(path)], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    calls = summarize_calls(process.stdout)
    _, error = process.communicate(timeout=120)
    if process.returncode:
        raise ValueError("Offline disassembler failed: " + error[:200])
    return {**source, "sha256": hashlib.sha256(data).hexdigest(), "elfClass": data[4] * 32,
            "needed": re.findall(r"\(NEEDED\).*?\[(.*?)\]", dynamic), **symbols, **calls,
            "strings": public_strings, "matchedStrings": string_count, "stringsTruncated": string_count > len(public_strings),
            "inspectionComplete": True}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--inputs", type=Path, required=True)
    parser.add_argument("--workspace", type=Path, required=True)
    args = parser.parse_args()
    manifest = json.loads(args.inputs.read_text())
    sources = manifest["files"]
    if not 0 < len(sources) <= 8 or sum(s["bytes"] for s in sources) > 32 * 1024 * 1024:
        raise ValueError("Manifest exceeds audit budget")
    args.workspace.mkdir(parents=True, exist_ok=True)
    report = {"schema": 1, "scope": "static-public-mirror-inputs-no-donor-execution", "files": [], "errors": [],
              "readyToInstall": False, "runtimeTested": False, "inspectionComplete": False}
    for source in sources:
        try:
            content = download(source)
            path = args.workspace / (source["id"] + ".elf")
            path.write_bytes(content)
            report["files"].append(inspect(path, source))
        except Exception as error:
            report["errors"].append({"input": source.get("id"), "error": type(error).__name__, "detail": str(error)[:240]})
    report["inspectionComplete"] = not report["errors"] and len(report["files"]) == len(sources)
    encoded = (json.dumps(report, indent=2) + "\n").encode()
    if len(encoded) > MAX_REPORT:
        raise ValueError("Report exceeds small-evidence budget")
    (args.workspace / "face-software-donors.json").write_bytes(encoded)
    print(json.dumps({"files": len(report["files"]), "errors": len(report["errors"]), "reportBytes": len(encoded)}))
    if not report["inspectionComplete"]:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
