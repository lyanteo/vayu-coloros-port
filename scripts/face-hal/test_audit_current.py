import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from audit_current import main, vendor_config


class LinkerConfigTests(unittest.TestCase):
    def test_append_preserves_paths_and_namespace_links_in_order(self):
        config = vendor_config("""[system]
namespace.default.search.paths = /irrelevant
[vendor]
namespace.default.search.paths = /odm/${LIB}
namespace.default.search.paths += /vendor/${LIB}
namespace.default.links = system
namespace.default.links += vndk
namespace.default.link.system.shared_libs = libc.so
namespace.default.link.system.shared_libs += libm.so
[other]
namespace.default.search.paths = /also-irrelevant
""")
        self.assertEqual(config["namespace.default.search.paths"], "/odm/${LIB}:/vendor/${LIB}")
        self.assertEqual(config["namespace.default.links"], "system,vndk")
        self.assertEqual(config["namespace.default.link.system.shared_libs"], "libc.so:libm.so")

    def test_executable_dependencies_and_strong_imports_are_audited(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            library = root / "donor/vendor/lib64/libFaceService.so"
            library.parent.mkdir(parents=True)
            library.write_bytes(b"library fixture")
            service = root / "face-service"
            service.write_bytes(b"service fixture")
            config = root / "ld.config.txt"
            config.write_text("[vendor]\nnamespace.default.search.paths = /vendor/${LIB}\n")
            output = root / "audit.json"
            def elf(path):
                if path == library:
                    return {"needed": [], "imports": [], "exports": [{"name": "provided"}]}
                self.assertEqual(path, service)
                return {"needed": ["missing-service-dependency.so"], "exports": [],
                        "imports": [{"name": "provided", "binding": "GLOBAL"},
                                    {"name": "unresolved", "binding": "GLOBAL"}]}
            with patch("audit_current.inspect_elf", side_effect=elf):
                report = main(root / "donor", service, output, config)
            self.assertEqual(len(report["entryPoints"]), 2)
            self.assertEqual(report["missingLibraries"], [{
                "consumer": "default:/vendor/bin/hw/face-service", "needed": "missing-service-dependency.so"}])
            self.assertEqual(report["unmatchedStrongImports"], [{
                "consumer": "default:/vendor/bin/hw/face-service", "symbol": "unresolved"}])
            self.assertFalse(report["runtimeTested"])
            self.assertFalse(report["readyToInstall"])


if __name__ == "__main__":
    unittest.main()
