#!/usr/bin/env python3
"""Compare an offline Face library scenario with the phone's vendor namespace.

Reads ELF metadata only. It never loads a donor library, opens a driver, or
changes the running phone. Matching symbols are necessary, not sufficient.
"""

import argparse
import hashlib
import json
from pathlib import Path

from inspect_face import inspect_elf


ROOT = Path(__file__).resolve().parent
DONOR = ROOT / "evidence/48451790751/native-inputs"
OUTPUT = ROOT / "current-native-link-audit.json"


def vendor_config(raw):
    config = {}
    section = None
    for line in raw.splitlines():
        line = line.strip()
        if line.startswith("["):
            section = line
        elif section == "[vendor]" and "=" in line and not line.startswith("#"):
            key, value = (part.strip() for part in line.split("=", 1))
            append = key.endswith("+")
            key = key.removesuffix("+").strip()
            separator = "," if key.endswith(".links") else ":"
            config[key] = config[key] + separator + value if append and key in config else value
    return config


def main(donor=DONOR, service=None, output=OUTPUT, config_path=Path("/linkerconfig/ld.config.txt")):
    raw = config_path.read_text()
    config = vendor_config(raw)

    supplied = {}
    for path in (donor / "vendor/lib64").glob("*"):
        if path.is_file() and (path.name.startswith(("libFaceService", "libsecfr_", "vendor.samsung.hardware.biometrics.face")) or path.name == "cdsp_face.so"):
            supplied["/vendor/lib64/" + path.name] = path

    inaccessible = set()

    def paths(namespace):
        value = config.get(f"namespace.{namespace}.search.paths", "").replace("${LIB}", "lib64")
        return [entry for entry in value.split(":") if entry]

    def resolve(name, namespace, visited=()):
        if namespace in visited:
            return None
        for directory in paths(namespace):
            logical = directory + "/" + name
            if namespace == "default" and logical in supplied:
                return namespace, logical, supplied[logical], "offline-donor-scenario"
            candidate = Path(logical)
            try:
                if candidate.is_file():
                    return namespace, logical, candidate, "current-phone"
            except OSError:
                inaccessible.add(logical)
        for linked in config.get(f"namespace.{namespace}.links", "").split(","):
            linked = linked.strip()
            if not linked:
                continue
            prefix = f"namespace.{namespace}.link.{linked}."
            allowed = config.get(prefix + "shared_libs", "").split(":")
            if name in allowed or config.get(prefix + "allow_all_shared_libs") == "true":
                found = resolve(name, linked, (*visited, namespace))
                if found:
                    return found
        return None

    objects = {}
    missing = []

    def visit(resolved):
        namespace, logical, file, origin = resolved
        key = namespace + ":" + logical
        if key in objects:
            return key
        elf = inspect_elf(file)
        if elf is None:
            raise ValueError("Expected ELF: " + logical)
        record = {"namespace": namespace, "path": logical, "source": str(file), "origin": origin,
                  "sha256": hashlib.sha256(file.read_bytes()).hexdigest(), "elf": elf, "dependencies": []}
        objects[key] = record
        for name in elf["needed"]:
            provider = resolve(name, namespace)
            if provider is None:
                missing.append({"consumer": key, "needed": name})
            else:
                record["dependencies"].append(visit(provider))
        return key

    entry_points = []
    if service is not None:
        entry_points.append(visit(("default", "/vendor/bin/hw/" + service.name,
                                   service, "offline-donor-service")))
    root = resolve("libFaceService.so", "default")
    if root is None:
        raise ValueError("Donor Face service library unavailable")
    entry_points.append(visit(root))
    # Collect exact/versioned export names. Unversioned imports may bind to a
    # default (@@) export; non-default (@) versions require the same version.
    exports = set()
    for record in objects.values():
        for symbol in record["elf"]["exports"]:
            name = symbol["name"]
            exports.add(name.replace("@@", "@"))
            if "@@" in name:
                exports.add(name.split("@@", 1)[0])
    unmatched = []
    for key, record in objects.items():
        if not record["origin"].startswith("offline-donor-"):
            continue
        for symbol in record["elf"]["imports"]:
            if symbol["binding"] == "GLOBAL" and symbol["name"] not in exports:
                unmatched.append({"consumer": key, "symbol": symbol["name"]})
    report = {
        "scope": "offline-donor-scenario-with-current-vendor-namespace-config",
        "configSource": str(config_path), "configSha256": hashlib.sha256(raw.encode()).hexdigest(),
        "namespaceSettings": config, "scenarioOverrides": {key: str(value) for key, value in supplied.items()},
        "entryPoints": entry_points, "serviceExecutable": str(service) if service is not None else None,
        "objects": objects, "missingLibraries": missing, "unmatchedStrongImports": unmatched,
        "inaccessiblePaths": sorted(inaccessible), "runtimeTested": False, "readyToInstall": False,
        "limitations": ["Service executable included as an offline entry point." if service is not None
                         else "No service executable has been supplied in this scenario.",
                        "Matching export names and versions do not prove C++ ABI, linker lookup order, camera, DSP or TEE compatibility.",
                        "Unmatched strong imports have no matching export in this dependency graph; no library was loaded."],
    }
    output.write_text(json.dumps(report, indent=2) + "\n")
    print("Read-only graph:", len(objects), "objects;", len(missing), "missing libraries;", len(unmatched), "unmatched strong imports")
    print("Missing libraries:", json.dumps(missing))
    print("Unmatched donor imports:", json.dumps(unmatched))
    return report


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--donor", type=Path, default=DONOR)
    parser.add_argument("--service", type=Path)
    parser.add_argument("--output", type=Path, default=OUTPUT)
    options = parser.parse_args()
    main(options.donor, options.service, options.output)
