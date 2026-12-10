import unittest

from audit_current import vendor_config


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


if __name__ == "__main__":
    unittest.main()
