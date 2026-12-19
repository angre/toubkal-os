import re
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
PACKAGE_LISTS = ROOT / "build" / "config" / "package-lists"
PACKAGE_NAME = re.compile(r"^[a-z0-9][a-z0-9+.-]*$")


class PackageListTests(unittest.TestCase):
    def test_package_lists_exist_and_are_not_empty(self):
        lists = sorted(PACKAGE_LISTS.glob("*.list.chroot"))
        self.assertTrue(lists, "No live-build package lists found")

        for package_list in lists:
            with self.subTest(package_list=package_list.name):
                packages = [
                    line.strip()
                    for line in package_list.read_text(encoding="utf-8").splitlines()
                    if line.strip() and not line.lstrip().startswith("#")
                ]
                self.assertTrue(packages, "Package list is empty")
                self.assertEqual(len(packages), len(set(packages)), "Duplicate package")
                for package in packages:
                    self.assertRegex(package, PACKAGE_NAME)


if __name__ == "__main__":
    unittest.main()
