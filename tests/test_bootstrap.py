"""Automated tests for server-setup bootstrap and provisioning scripts."""

import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest

REPO_ROOT = Path(__file__).resolve().parent.parent
COMMON_SH = REPO_ROOT / "scripts" / "lib" / "common.sh"
BOOTSTRAP_SH = REPO_ROOT / "bootstrap.sh"
ANSI_ESCAPE_RE = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")


def strip_ansi(text: str) -> str:
    """Remove ANSI color and cursor escape sequences from command output."""
    return ANSI_ESCAPE_RE.sub("", text)


def run_bootstrap(*args: str) -> subprocess.CompletedProcess[str]:
    """Execute bootstrap.sh with the given CLI arguments in non-interactive mode."""
    return subprocess.run(
        ["bash", str(BOOTSTRAP_SH), *args],
        cwd=REPO_ROOT,
        stdin=subprocess.DEVNULL,
        capture_output=True,
        text=True,
        timeout=30,
    )


def run_is_ubuntu_server(os_release_body: str) -> subprocess.CompletedProcess[str]:
    """Run is_ubuntu_server from common.sh against a temporary os-release file."""
    with tempfile.TemporaryDirectory() as tmpdir:
        os_release_path = Path(tmpdir) / "os-release"
        os_release_path.write_text(os_release_body, encoding="utf-8")

        env = os.environ.copy()
        env["SERVER_OS_RELEASE"] = str(os_release_path)

        return subprocess.run(
            ["bash", "-c", 'source "$1" && is_ubuntu_server', "_", str(COMMON_SH)],
            cwd=REPO_ROOT,
            env=env,
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            timeout=15,
        )


class TestBootstrapSuite(unittest.TestCase):
    """Test suite covering Bash syntax, OS checks, dry-runs, and guarded failures."""

    def test_bash_syntax_all_scripts(self) -> None:
        """All shell scripts across root, scripts, and scripts/lib pass bash -n."""
        script_groups = [
            ("bootstrap.sh", [BOOTSTRAP_SH]),
            ("scripts/*.sh", sorted((REPO_ROOT / "scripts").glob("*.sh"))),
            ("scripts/lib/*.sh", sorted((REPO_ROOT / "scripts" / "lib").glob("*.sh"))),
        ]

        for group_name, scripts in script_groups:
            self.assertTrue(scripts, f"Expected at least one script in {group_name}")
            for script in scripts:
                with self.subTest(script=str(script.relative_to(REPO_ROOT))):
                    result = subprocess.run(
                        ["bash", "-n", str(script)],
                        capture_output=True,
                        text=True,
                        timeout=15,
                    )
                    self.assertEqual(
                        result.returncode,
                        0,
                        f"bash -n failed for {script}: {result.stderr}",
                    )

    def test_no_quoted_tilde_literals(self) -> None:
        """No double-quoted tilde literals (SC2088) appear in shell scripts."""
        scripts = [BOOTSTRAP_SH, *sorted((REPO_ROOT / "scripts").rglob("*.sh"))]
        for script in scripts:
            with self.subTest(script=str(script.relative_to(REPO_ROOT))):
                content = script.read_text(encoding="utf-8")
                self.assertNotIn(
                    '"~/',
                    content,
                    f"Found double-quoted tilde literal in {script.relative_to(REPO_ROOT)}",
                )

    def test_shellcheck_warnings(self) -> None:
        """All shell scripts pass shellcheck --severity=warning -x when available."""
        shellcheck = shutil.which("shellcheck")
        if shellcheck is None:
            self.skipTest("shellcheck is not installed")

        scripts = [BOOTSTRAP_SH, *sorted((REPO_ROOT / "scripts").rglob("*.sh"))]
        result = subprocess.run(
            [shellcheck, "--severity=warning", "-x", *(str(s) for s in scripts)],
            cwd=REPO_ROOT,
            capture_output=True,
            text=True,
            timeout=30,
        )
        self.assertEqual(
            result.returncode,
            0,
            f"shellcheck failed:\n{result.stdout}\n{result.stderr}",
        )

    def test_is_ubuntu_server_detection(self) -> None:
        """is_ubuntu_server matches Ubuntu Server and rejects non-Ubuntu hosts."""
        ubuntu_result = run_is_ubuntu_server('ID=ubuntu\nNAME="Ubuntu"\n')
        self.assertEqual(ubuntu_result.returncode, 0, ubuntu_result.stderr)

        fedora_result = run_is_ubuntu_server('ID=fedora\nNAME="Fedora Linux"\n')
        self.assertNotEqual(fedora_result.returncode, 0)

        desktop_result = run_is_ubuntu_server('ID=ubuntu\nVARIANT_ID=desktop\n')
        self.assertNotEqual(desktop_result.returncode, 0)

    def test_bootstrap_dry_run_base(self) -> None:
        """Base profile dry-run succeeds, runs stages 00-02, and skips stage 03."""
        result = run_bootstrap("--profile", "base", "--dry-run")
        output = strip_ansi(result.stdout + result.stderr)

        self.assertEqual(result.returncode, 0, f"Base dry-run failed:\n{output}")
        for stage in ("00", "01", "02"):
            self.assertRegex(
                output,
                rf"\[{stage}/",
                f"Expected stage {stage} marker in base dry-run output:\n{output}",
            )
        self.assertNotRegex(output, r"\[03/")
        self.assertIn("Skipping stage 03", output)

    def test_bootstrap_dry_run_docker(self) -> None:
        """Docker profile dry-run succeeds and runs stages 00-03."""
        result = run_bootstrap("--profile", "docker", "--dry-run")
        output = strip_ansi(result.stdout + result.stderr)

        self.assertEqual(result.returncode, 0, f"Docker dry-run failed:\n{output}")
        for stage in ("00", "01", "02", "03"):
            self.assertRegex(
                output,
                rf"\[{stage}/",
                f"Expected stage {stage} marker in docker dry-run output:\n{output}",
            )

    def test_bootstrap_single_stage_03_dry_run(self) -> None:
        """Explicit --stage 03 runs stage 03 even under the default base profile."""
        result = run_bootstrap("--stage", "03", "--dry-run")
        output = strip_ansi(result.stdout + result.stderr)

        self.assertEqual(result.returncode, 0, f"Stage 03 dry-run failed:\n{output}")
        self.assertRegex(output, r"\[03/")
        self.assertNotRegex(output, r"\[00/")

    def test_bootstrap_rejects_invalid_profile(self) -> None:
        """Unsupported profile 'windows' exits non-zero with an error message."""
        result = run_bootstrap("--profile", "windows", "--dry-run")
        output = strip_ansi(result.stdout + result.stderr)

        self.assertNotEqual(result.returncode, 0, "Expected non-zero exit for invalid profile")
        self.assertTrue(output.strip(), "Expected an error message for invalid profile")
        self.assertRegex(output.lower(), r"(windows|profile|invalid)")

    def test_bootstrap_rejects_invalid_stage(self) -> None:
        """Out-of-range stage '99' exits non-zero with an error message."""
        result = run_bootstrap("--stage", "99", "--dry-run")
        output = strip_ansi(result.stdout + result.stderr)

        self.assertNotEqual(result.returncode, 0, "Expected non-zero exit for invalid stage")
        self.assertTrue(output.strip(), "Expected an error message for invalid stage")
        self.assertRegex(output.lower(), r"(99|stage|invalid)")


if __name__ == "__main__":
    unittest.main()
