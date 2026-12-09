"""Offline uploader tests using temporary Git remotes and a fake curl, or the real curl sending to a local endpoint. Run: python3 upload-cf.test.py."""

from email.parser import BytesParser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import io
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import threading
import unittest
import zipfile


SCRIPT = Path(__file__).with_name("upload-cf.sh").resolve()
GIT = shutil.which("git")
CURL = shutil.which("curl")


def write_bundle(path, directories=("Questie", "QuestieDB", "QuestieTrace")):
    with zipfile.ZipFile(path, "w") as bundle:
        for directory in directories:
            bundle.writestr(f"{directory}/{directory}.toc", directory)


def serve_upload_endpoint(test, status):
    """Starts a local endpoint for the real curl; returns its URL and the form fields it will receive."""
    fields = {}

    class Endpoint(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"  # Answers curl's "Expect: 100-continue" instead of making it wait.

        def do_POST(self):
            body = self.rfile.read(int(self.headers["Content-Length"]))
            form = BytesParser().parsebytes(f"Content-Type: {self.headers['Content-Type']}\r\n\r\n".encode() + body)
            for part in form.get_payload():
                fields[part.get_param("name", header="content-disposition")] = part.get_payload(decode=True)
            response = b'{"id":123}'
            self.send_response(status)
            self.send_header("Content-Length", str(len(response)))
            self.end_headers()
            self.wfile.write(response)

        def log_message(self, *_):
            pass

    server = ThreadingHTTPServer(("127.0.0.1", 0), Endpoint)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    test.addCleanup(server.server_close)
    test.addCleanup(server.shutdown)
    return f"http://127.0.0.1:{server.server_port}/", fields


@unittest.skipUnless(GIT and all(map(shutil.which, ("jq", "zip", "unzip"))), "git, jq, zip and unzip are required")
class CurseForgeUploadTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.remote = self.root / "origin.git"
        self.work = self.root / "work"
        self.bin = self.root / "bin"
        self.bin.mkdir()
        subprocess.run([GIT, "init", "--bare", "-q", str(self.remote)], check=True)
        subprocess.run([GIT, "clone", "-q", str(self.remote), str(self.work)], check=True, capture_output=True)
        self.git("-c", "user.name=Test", "-c", "user.email=test@example.org", "commit", "--allow-empty", "-qm", "Source")
        self.commit = self.git("rev-parse", "HEAD")
        self.tag = "bundle/v12.0.0+v1.0.0"
        self.marker = "bundle/curse/v12.0.0+v1.0.0"
        self.release_dir = self.work / "releases/v12.0.0"
        self.release_dir.mkdir(parents=True)
        self.zip = self.release_dir / "Questie-v12.0.0+v1.0.0.zip"
        write_bundle(self.zip)
        self.manifest = {
            "questie": {"version": "12.0.0", "producerCommit": self.commit},
            "questiedb": {"version": "1.0.0"},
            "releases": [{"filename": self.zip.name}],
        }
        self.manifest_path = self.release_dir / "release.json"
        self.manifest_path.write_text(json.dumps(self.manifest))
        (self.work / "CHANGELOG.md").write_text("Test release notes\n")
        self.calls = self.root / "uploads"
        self.env = dict(os.environ, PATH=str(self.bin) + os.pathsep + os.environ["PATH"],
                        CF_API_TOKEN="test-token", UPLOAD_LOG=str(self.calls), EXPECTED_MARKER=self.marker,
                        UPLOAD_STATUS="200", UPLOAD_EXIT="0", REAL_GIT=GIT, REMOTE_PATH=str(self.remote),
                        BUNDLE_COMMIT=self.commit, RELEASE_DIR="releases/v12.0.0", BUNDLED_ZIP=self.zip.name)
        self.stub("curl", '''#!/bin/sh
"$REAL_GIT" ls-remote --exit-code --tags origin "refs/tags/$EXPECTED_MARKER" >/dev/null || exit 33
printf 'upload\\n' >> "$UPLOAD_LOG"
printf '%s\\n' "$@" > "$UPLOAD_LOG.args"
for argument; do case "$argument" in file=@*) cp "${argument#file=@}" "$UPLOAD_LOG.zip" ;; esac; done
printf '{"id":123}' > response.txt
printf '%s' "$UPLOAD_STATUS"
exit "$UPLOAD_EXIT"
''')

    def git(self, *args):
        return subprocess.check_output([GIT, "-C", str(self.work), *args], text=True, stderr=subprocess.PIPE).strip()

    def stub(self, name, contents):
        path = self.bin / name
        path.write_text(contents)
        path.chmod(0o755)

    def publish_bundle_tag(self):
        self.git("push", "origin", f"{self.commit}:refs/tags/{self.tag}")

    def run_upload(self):
        return subprocess.run(["/bin/sh", str(SCRIPT), self.tag], cwd=self.work,
                              env=self.env, text=True, capture_output=True)

    def has_remote_marker(self):
        return bool(self.git("ls-remote", "--tags", "origin", f"refs/tags/{self.marker}"))

    def test_requires_git_before_doing_anything(self):
        self.env["PATH"] = str(self.root / "empty-path")
        result = self.run_upload()
        self.assertNotEqual(0, result.returncode)
        self.assertIn("Git is required", result.stderr)
        self.assertFalse(self.calls.exists())

    def test_requires_remote_bundle_even_if_a_stale_local_tag_exists(self):
        self.git("tag", self.tag)
        result = self.run_upload()
        self.assertNotEqual(0, result.returncode)
        self.assertIn("does not exist on origin", result.stderr)
        self.assertFalse(self.has_remote_marker())
        self.assertFalse(self.calls.exists())

    def test_missing_zip_fails_without_reserving_or_uploading(self):
        self.publish_bundle_tag()
        self.zip.unlink()
        result = self.run_upload()
        self.assertEqual(1, result.returncode)
        self.assertIn(f"Artifact releases/v12.0.0/{self.zip.name} not found", result.stderr)
        self.assertNotIn("git push origin --delete", result.stderr)
        self.assertFalse(self.has_remote_marker())
        self.assertFalse(self.calls.exists())

    def test_fetches_bundle_and_reserves_before_uploading_the_workflow_zip(self):
        self.publish_bundle_tag()
        self.assertEqual("", self.git("tag", "--list", self.tag))
        result = self.run_upload()
        self.assertEqual(0, result.returncode, result.stderr)
        self.assertNotIn("git push origin --delete", result.stderr)
        self.assertTrue(self.has_remote_marker())
        self.assertEqual("upload\n", self.calls.read_text())
        arguments = Path(str(self.calls) + ".args").read_text()
        self.assertIn("file=@releases/v12.0.0/Questie-v12.0.0.zip", arguments)
        self.assertIn('"releaseType": "release"', arguments)
        self.assertIn('"displayName": "v12.0.0"', arguments)
        self.assertIn('{slug: "questiedb", type: "requiredDependency"}', arguments)
        self.assertNotIn("questietrace", arguments)
        with zipfile.ZipFile(str(self.calls) + ".zip") as uploaded:
            self.assertEqual(["Questie/Questie.toc", "QuestieTrace/QuestieTrace.toc"], uploaded.namelist())
        with zipfile.ZipFile(self.zip) as bundle:
            self.assertIn("QuestieDB/QuestieDB.toc", bundle.namelist())
        self.assertIn(self.commit, self.git("ls-remote", "--tags", "origin", f"refs/tags/{self.marker}"))

    def test_should_fail_without_reserving_when_the_bundle_lacks_questiedb(self):
        self.publish_bundle_tag()
        write_bundle(self.zip, ("Questie", "QuestieTrace"))
        result = self.run_upload()
        self.assertEqual(1, result.returncode, result.stderr)
        self.assertIn("contains no QuestieDB directory", result.stderr)
        self.assertFalse(self.has_remote_marker())
        self.assertFalse(self.calls.exists())

    def test_should_fail_without_reserving_when_the_bundle_has_other_top_level_files(self):
        self.publish_bundle_tag()
        write_bundle(self.zip, ("Questie", "QuestieDB", "QuestieTrace", "Other"))
        result = self.run_upload()
        self.assertEqual(1, result.returncode, result.stderr)
        self.assertIn("nothing outside Questie/ and QuestieTrace/", result.stderr)
        self.assertFalse(self.has_remote_marker())
        self.assertFalse(self.calls.exists())

    def test_should_fail_without_reserving_when_the_bundle_lacks_questietrace(self):
        self.publish_bundle_tag()
        write_bundle(self.zip, ("Questie", "QuestieDB"))
        result = self.run_upload()
        self.assertEqual(1, result.returncode, result.stderr)
        self.assertIn("must contain Questie and QuestieTrace TOCs", result.stderr)
        self.assertFalse(self.has_remote_marker())
        self.assertFalse(self.calls.exists())

    def test_manifest_mismatches_fail_without_reserving_or_uploading(self):
        self.publish_bundle_tag()
        for section, field, value, message in (
            ("questie", "version", "11.0.0", "Release tag"),
            ("questiedb", "version", "0.9.0", "Release tag"),
            ("questie", "producerCommit", "0" * 40, "Manifest commit"),
        ):
            with self.subTest(section=section, field=field):
                manifest = json.loads(json.dumps(self.manifest))
                manifest[section][field] = value
                self.manifest_path.write_text(json.dumps(manifest))
                result = self.run_upload()
                self.assertEqual(1, result.returncode, result.stderr)
                self.assertIn(f"Bundle validation failed: {message}", result.stderr)
                self.assertFalse(self.has_remote_marker())
                self.assertFalse(self.calls.exists())

    def test_manifest_strings_are_not_coerced_or_trimmed(self):
        self.publish_bundle_tag()
        for value in (None, 12, {}, [], "", "12.0.0\n", "12.0.0\u0000"):
            with self.subTest(value=value):
                self.manifest["questie"]["version"] = value
                self.manifest_path.write_text(json.dumps(self.manifest))
                result = self.run_upload()
                self.assertEqual(1, result.returncode, result.stderr)
                self.assertIn(".questie.version must be a nonempty string", result.stderr)
                self.assertFalse(self.has_remote_marker())
                self.assertFalse(self.calls.exists())

    def test_missing_or_invalid_manifest_fails_without_reserving_or_uploading(self):
        self.publish_bundle_tag()
        for contents in (None, "", "not json", "{}", json.dumps(self.manifest) * 2):
            with self.subTest(contents=contents):
                if contents is None:
                    self.manifest_path.unlink()
                else:
                    self.manifest_path.write_text(contents)
                result = self.run_upload()
                self.assertEqual(1, result.returncode, result.stderr)
                self.assertIn("Bundle validation failed", result.stderr)
                self.assertFalse(self.has_remote_marker())
                self.assertFalse(self.calls.exists())

    def test_zip_must_match_manifest_filename(self):
        self.publish_bundle_tag()
        self.manifest["releases"][0]["filename"] = "Questie-v11.0.0+v1.0.0.zip"
        self.manifest_path.write_text(json.dumps(self.manifest))
        result = self.run_upload()
        self.assertEqual(1, result.returncode, result.stderr)
        self.assertIn(f"Selected ZIP {self.zip.name} does not match manifest ZIP", result.stderr)
        self.assertFalse(self.has_remote_marker())
        self.assertFalse(self.calls.exists())

    def test_existing_reservation_blocks_a_second_upload(self):
        self.publish_bundle_tag()
        self.assertEqual(0, self.run_upload().returncode)
        result = self.run_upload()
        self.assertNotEqual(0, result.returncode)
        self.assertIn("already exists", result.stderr)
        self.assertIn(f'git push origin --delete "{self.marker}"', result.stderr)
        self.assertIn("Only if no upload was accepted", result.stderr)
        self.assertEqual("upload\n", self.calls.read_text())

    def test_failed_http_upload_keeps_reservation_and_blocks_retry(self):
        self.publish_bundle_tag()
        self.env["UPLOAD_STATUS"] = "500"
        result = self.run_upload()
        self.assertEqual(1, result.returncode)
        self.assertIn(f'git push origin --delete "{self.marker}"', result.stderr)
        self.assertTrue(self.has_remote_marker())
        self.assertNotEqual(0, self.run_upload().returncode)
        self.assertEqual("upload\n", self.calls.read_text())

    def test_transport_failure_keeps_reservation(self):
        self.publish_bundle_tag()
        self.env["UPLOAD_EXIT"] = "7"
        result = self.run_upload()
        self.assertEqual(7, result.returncode)
        self.assertIn(f'git push origin --delete "{self.marker}"', result.stderr)
        self.assertTrue(self.has_remote_marker())

    def test_fetch_failure_does_not_reserve_or_upload(self):
        self.publish_bundle_tag()
        self.stub("git", '#!/bin/sh\nif [ "$1" = fetch ]; then exit 128; fi\nexec "$REAL_GIT" "$@"\n')
        self.assertNotEqual(0, self.run_upload().returncode)
        self.assertFalse(self.has_remote_marker())
        self.assertFalse(self.calls.exists())

    def test_push_failure_after_acceptance_keeps_marker_and_prints_recovery(self):
        self.publish_bundle_tag()
        self.stub("git", '''#!/bin/sh
if [ "$1" = push ]; then
  "$REAL_GIT" "$@" >&2 || exit "$?"
  exit 128
fi
exec "$REAL_GIT" "$@"
''')
        result = self.run_upload()
        self.assertEqual(128, result.returncode)
        self.assertIn(f'git push origin --delete "{self.marker}"', result.stderr)
        self.assertTrue(self.has_remote_marker())
        self.assertFalse(self.calls.exists())

    def test_concurrent_same_commit_reservation_cannot_upload_twice(self):
        self.publish_bundle_tag()
        self.stub("git", '''#!/bin/sh
if [ "$1" = push ]; then
  "$REAL_GIT" --git-dir="$REMOTE_PATH" update-ref "refs/tags/$EXPECTED_MARKER" "$BUNDLE_COMMIT"
fi
exec "$REAL_GIT" "$@"
''')
        result = self.run_upload()
        self.assertNotEqual(0, result.returncode)
        self.assertIn("not newly created", result.stderr)
        self.assertIn(f'git push origin --delete "{self.marker}"', result.stderr)
        self.assertTrue(self.has_remote_marker())
        self.assertFalse(self.calls.exists())

    def test_component_version_cannot_hide_a_beta_suffix_from_validation(self):
        for component in ("questie", "questiedb"):
            with self.subTest(component=component):
                manifest = json.loads(json.dumps(self.manifest))
                manifest[component]["version"] += "-pre.0000000"
                self.tag = f"bundle/v{manifest['questie']['version']}+v{manifest['questiedb']['version']}"
                self.marker = self.tag.replace("bundle/", "bundle/curse/", 1)
                self.env["EXPECTED_MARKER"] = self.marker
                filename = f"Questie-{self.tag.removeprefix('bundle/')}.zip"
                (self.release_dir / filename).write_bytes(self.zip.read_bytes())
                self.env["BUNDLED_ZIP"] = filename
                manifest["releases"][0]["filename"] = filename
                self.manifest_path.write_text(json.dumps(manifest))
                self.publish_bundle_tag()

                result = self.run_upload()
                self.assertEqual(1, result.returncode, result.stderr)
                self.assertIn(f"{component}.version must not contain a -pre. suffix", result.stderr)
                self.assertFalse(self.has_remote_marker())
                self.assertFalse(self.calls.exists())

    def test_beta_suffix_must_match_the_tag_commit_prefix(self):
        for suffix in ("0000000", self.commit[:8]):
            with self.subTest(suffix=suffix):
                self.tag = f"bundle/v12.0.0-pre.{suffix}+v1.0.0"
                self.marker = f"bundle/curse/v12.0.0-pre.{suffix}+v1.0.0"
                self.env["EXPECTED_MARKER"] = self.marker
                filename = f"Questie-v12.0.0-pre.{suffix}+v1.0.0.zip"
                (self.release_dir / filename).write_bytes(self.zip.read_bytes())
                self.env["BUNDLED_ZIP"] = filename
                self.manifest["releases"][0]["filename"] = filename
                self.manifest_path.write_text(json.dumps(self.manifest))
                self.publish_bundle_tag()
                result = self.run_upload()
                self.assertEqual(1, result.returncode, result.stderr)
                self.assertIn("Bundle validation failed", result.stderr)
                self.assertFalse(self.has_remote_marker())
                self.assertFalse(self.calls.exists())

    def test_prerelease_has_its_own_reservation_and_beta_upload_type(self):
        self.tag = f"bundle/v12.0.0-pre.{self.commit[:7]}+v1.0.0"
        self.marker = f"bundle/curse/v12.0.0-pre.{self.commit[:7]}+v1.0.0"
        self.env["EXPECTED_MARKER"] = self.marker
        self.publish_bundle_tag()

        # A beta tag must not silently upload the stable archive.
        result = self.run_upload()
        self.assertEqual(1, result.returncode, result.stderr)
        self.assertFalse(self.has_remote_marker())
        self.assertFalse(self.calls.exists())

        beta_zip = f"Questie-v12.0.0-pre.{self.commit[:7]}+v1.0.0.zip"
        self.zip.rename(self.release_dir / beta_zip)
        self.env["BUNDLED_ZIP"] = beta_zip
        self.manifest["releases"][0]["filename"] = beta_zip
        self.manifest_path.write_text(json.dumps(self.manifest))
        result = self.run_upload()
        self.assertEqual(0, result.returncode, result.stderr)
        self.assertTrue(self.has_remote_marker())
        arguments = Path(str(self.calls) + ".args").read_text()
        self.assertIn('"releaseType": "beta"', arguments)
        self.assertIn(f'"displayName": "v12.0.0-pre.{self.commit[:7]}"', arguments)

    @unittest.skipUnless(CURL, "curl is required")
    def test_real_curl_sends_semicolon_changelog_and_zip_intact(self):
        # Uses the real curl: curl -F ends a form value at ";" and reads the rest as field options.
        changelog = "- Addons ask QuestieDB for a contract by name; the old global is going away\n"
        (self.work / "CHANGELOG.md").write_text(changelog)
        url, fields = serve_upload_endpoint(self, 200)
        self.env.update(REAL_CURL=CURL, UPLOAD_URL=url)
        self.stub("curl", '''#!/bin/sh
# Send the script's request to the local endpoint instead of the upload site.
for argument; do
  shift
  case "$argument" in https://*) argument="$UPLOAD_URL" ;; esac
  set -- "$@" "$argument"
done
exec "$REAL_CURL" "$@"
''')
        self.publish_bundle_tag()
        result = self.run_upload()
        self.assertEqual(0, result.returncode, result.stderr)
        metadata = fields["metadata"].decode()
        # CurseForge accepts the unquoted relation keys, so check the parts in place instead of parsing strict JSON.
        self.assertIn(f'"changelog": {json.dumps(changelog)},', metadata)
        self.assertIn('{slug: "questiedb", type: "requiredDependency"}', metadata)
        with zipfile.ZipFile(io.BytesIO(fields["file"])) as uploaded:
            self.assertEqual(["Questie/Questie.toc", "QuestieTrace/QuestieTrace.toc"], uploaded.namelist())


if __name__ == "__main__":
    unittest.main()
