import pathlib
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[1]
INSTALLER = (ROOT / "install.sh").read_text(encoding="utf-8")


class InstallerContractTests(unittest.TestCase):
    def test_installer_targets_repository_main_by_default(self):
        self.assertIn('REPO_REF="${MISTAH_NEYMAR_REF:-main}"', INSTALLER)
        self.assertIn("MRNEYMAR/mistah-neymar-super-script", INSTALLER)

    def test_installer_validates_source_before_installing(self):
        self.assertIn('python3 -m py_compile "$TMP_FILE"', INSTALLER)
        self.assertIn('python3 "$TMP_FILE" --version', INSTALLER)

    def test_installer_serializes_runs_and_preserves_previous_copy(self):
        self.assertIn('flock -n 9', INSTALLER)
        self.assertIn('PREVIOUS_FILE=', INSTALLER)
        self.assertIn('restoring the previous application file', INSTALLER)

    def test_installer_includes_unzip_for_official_xray_installer(self):
        self.assertRegex(INSTALLER, r"apt-get install[\s\S]*?openssl unzip qrencode")

    def test_launcher_escalates_before_reading_root_only_application(self):
        self.assertLess(INSTALLER.index('exec sudo "$0" "$@"'),
                        INSTALLER.index('if [[ ! -r "$APP" ]]'))
        self.assertIn('install -o root -g root -m 0750', INSTALLER)

    def test_installer_does_not_delete_persistent_application_data(self):
        self.assertIn('DATA_DIR="/etc/veltrix"', INSTALLER)
        self.assertIn('BACKUP_DIR="/var/backups/veltrix"', INSTALLER)
        self.assertNotIn('rm -rf "$DATA_DIR"', INSTALLER)


if __name__ == "__main__":
    unittest.main()
