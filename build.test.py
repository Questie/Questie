"""Offline tests for release build preflight. Run with: python3 build.test.py."""
import json
import hashlib
import shutil
import os
import subprocess
from pathlib import Path
import tempfile
import unittest
import zipfile
from unittest.mock import patch

import build
import changelog


class ContractRequirementTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)

    def write_toc(self, name: str, text: str) -> str:
        path = self.root / name
        path.write_text(text, encoding="utf-8")
        return str(path)

    def test_reads_requirement_instead_of_hardcoding_current_contract(self):
        first = self.write_toc("Classic.toc", "## X-QuestieDB-Contract: 3\n")
        second = self.write_toc("Mists.toc", "## X-QuestieDB-Contract: 3\n")
        self.assertEqual(3, build.get_required_db_contract([first, second]))

    def test_rejects_missing_or_malformed_requirement(self):
        for value in ("", "0", "-1", "1.5", "2e0", "02", "two"):
            with self.subTest(value=value):
                path = self.write_toc("Questie.toc", "## X-QuestieDB-Contract: " + value + "\n")
                with self.assertRaisesRegex(ValueError, "positive integer X-QuestieDB-Contract"):
                    build.get_required_db_contract([path])
        path = self.write_toc("Questie.toc", "## Version: 1.0.0\n")
        with self.assertRaisesRegex(ValueError, "positive integer X-QuestieDB-Contract"):
            build.get_required_db_contract([path])

    def test_rejects_duplicate_requirement(self):
        path = self.write_toc("Questie.toc", "## X-QuestieDB-Contract: 2\n## X-QuestieDB-Contract: 2\n")
        with self.assertRaisesRegex(ValueError, "expected one"):
            build.get_required_db_contract([path])

    def test_metadata_keys_are_case_insensitive_like_the_client(self):
        path = self.write_toc("Questie.toc", "## x-questiedb-contract: 3\n")
        self.assertEqual(3, build.get_required_db_contract([path]))

    def test_rejects_case_insensitive_duplicate_requirement(self):
        path = self.write_toc("Questie.toc", "## X-QuestieDB-Contract: 2\n## x-questiedb-contract: 3\n")
        with self.assertRaisesRegex(ValueError, "expected one"):
            build.get_required_db_contract([path])

    def test_rejects_disagreement_between_flavors(self):
        first = self.write_toc("Classic.toc", "## X-QuestieDB-Contract: 2\n")
        second = self.write_toc("Mists.toc", "## X-QuestieDB-Contract: 3\n")
        with self.assertRaisesRegex(ValueError, "differs from 2"):
            build.get_required_db_contract([first, second])

    def test_rejects_invalid_metadata_before_touching_build_outputs(self):
        path = self.write_toc("Questie.toc", "## Version: 1.0.0\n")
        with patch.object(build, "tocs", {1: path}), patch.object(build, "allTocs", {1: [path]}), patch.object(build.shutil, "rmtree") as remove:
            with self.assertRaisesRegex(ValueError, "X-QuestieDB-Contract"):
                build.main()
            remove.assert_not_called()

    def test_committed_tocs_load_compatibility_check(self):
        root = Path(__file__).resolve().parent
        paths = [str(root / toc) for group in build.allTocs.values() for toc in group]
        self.assertGreater(build.get_required_db_contract(paths), 0)
        for path in paths:
            with self.subTest(toc=path):
                lines = Path(path).read_text(encoding="utf-8").splitlines()
                self.assertLess(lines.index("Modules\\VersionCheckDB.lua"), lines.index("Modules\\QuestieInit.lua"))

    def test_all_flavors_load_polygon_modules_in_dependency_order_before_main(self):
        root = Path(__file__).resolve().parent
        for toc in build.tocs.values():
            with self.subTest(toc=toc):
                lines = (root / toc).read_text(encoding="utf-8").splitlines()
                polygon = "Modules\\Map\\Polygon\\"
                self.assertEqual(1, lines.count(polygon + "PolygonGeometry.lua"))
                self.assertEqual(1, lines.count(polygon + "PolygonRenderer.lua"))
                self.assertEqual(1, lines.count(polygon + "PolygonRenderCache.lua"))
                self.assertEqual(1, lines.count(polygon + "PolygonNudging.lua"))
                self.assertEqual(1, lines.count(polygon + "QuestiePolygon.lua"))
                self.assertLess(lines.index(polygon + "PolygonGeometry.lua"), lines.index(polygon + "PolygonRenderer.lua"))
                self.assertLess(lines.index(polygon + "PolygonRenderer.lua"), lines.index(polygon + "PolygonRenderCache.lua"))
                self.assertLess(lines.index(polygon + "PolygonRenderCache.lua"), lines.index(polygon + "PolygonNudging.lua"))
                self.assertLess(lines.index(polygon + "PolygonNudging.lua"), lines.index(polygon + "QuestiePolygon.lua"))
                self.assertLess(lines.index(polygon + "QuestiePolygon.lua"), lines.index("Questie.lua"))


class SourceTagTests(unittest.TestCase):
    def test_build_version_ignores_a_newer_bundle_tag(self):
        with tempfile.TemporaryDirectory() as temporary:
            def git(*args):
                return subprocess.check_output(["git", "-C", temporary, "-c", "user.name=Test",
                                                "-c", "user.email=test@example.org", *args], text=True).strip()

            git("init", "-q")
            git("commit", "--allow-empty", "-qm", "Source release")
            git("tag", "v12.0.0")
            git("commit", "--allow-empty", "-qm", "Later work")
            git("tag", "-am", "Bundle", "bundle/v12.0.0+v1.0.0")
            with patch.object(build, "__file__", str(Path(temporary) / "build.py")):
                version, count, commit = build.get_git_information()
            self.assertEqual("v12.0.0", version)
            self.assertEqual("1", count)
            self.assertEqual(git("rev-parse", "--short", "HEAD"), commit)


class BuildModeTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        original_directory = Path.cwd()
        os.chdir(self.root)
        self.addCleanup(os.chdir, original_directory)
        for name in [toc for group in build.allTocs.values() for toc in group]:
            (self.root / name).write_text(
                "## Interface: 11508, 11509\n## Version: 11.38.0\n## X-QuestieDB-Contract: 2\n",
                encoding="utf-8",
            )
        (self.root / "Modules").mkdir()
        (self.root / "Modules/example.lua").write_text("return {}\n", encoding="utf-8")
        for name, value in (
            ("includedExpansions", []),
            ("filesToInclude", list(build.filesToInclude)),
            ("ignorePatterns", list(build.ignorePatterns)),
        ):
            self.enterContext(patch.object(build, name, value))
        self.enterContext(patch.object(build, "get_git_information", return_value=("v11.38.0", "2", "abc123def")))
        self.enterContext(patch.object(build, "get_branch", return_value="staticdb-cd"))
        self.enterContext(patch.object(build.subprocess, "check_output", return_value="e" * 40 + "\n"))
        self.questie_entries = [{"category": "fix", "text": "Fixed a Questie issue.", "commit": "f" * 40,
                                 "author": "Questie author", "coAuthors": []}]
        self.enterContext(patch.object(changelog, "get_changelog_entries", return_value=self.questie_entries))
        self.provider_zip = self.root / "provider.zip"
        self.write_provider_zip()
        self.database = {
            "repository": "https://github.com/Questie/QuestieDB",
            "version": "1.0.0", "producerCommit": "a" * 40, "questieCommit": "b" * 40,
            "contractVersion": 2, "minSupportedContract": 1,
            "artifacts": [{"flavor": "All", "file": "QuestieDB-1.0.0-all.zip", "bytes": self.provider_zip.stat().st_size,
                           "sha256": hashlib.sha256(self.provider_zip.read_bytes()).hexdigest()},
                          {"file": "other-format.tar", "future": True}],
            "futureField": {"preserve": [1, 2]},
            "changelog": [{"category": "db", "text": "Correct quest prerequisites.",
                           "commit": "c" * 40, "author": "Muehe", "coAuthors": ["Logonz"]}],
        }
        self.provider_manifest = {"releases": [{"filename": "QuestieDB-1.0.0-all.zip"}], "questiedb": self.database}
        self.trace_zip = self.root / "trace.zip"
        with zipfile.ZipFile(self.trace_zip, "w") as archive:
            for toc in ("QuestieTrace-Classic.toc", "QuestieTrace-Forever.toc"):
                archive.writestr("QuestieTrace/" + toc, "## Version: 1.10.0\n")
        self.trace = {
            "repository": "https://github.com/Questie/QuestieTrace",
            "version": "1.10.0", "producerCommit": "9" * 40,
            "artifacts": [{"file": "QuestieTrace-v1.10.0.zip", "bytes": self.trace_zip.stat().st_size,
                           "sha256": hashlib.sha256(self.trace_zip.read_bytes()).hexdigest()}],
        }
        self.trace_manifest = {"releases": [{"filename": "QuestieTrace-v1.10.0.zip"}], "questietrace": self.trace}
        self.downloads = self.enterContext(patch("urllib.request.urlretrieve", side_effect=self.download_provider))

    def write_provider_zip(self, version="1.0.0"):
        with zipfile.ZipFile(self.provider_zip, "w") as archive:
            for name in build.dbTocs.values():
                archive.writestr("QuestieDB/" + name,
                                 "## Version: " + version + "\n## X-BUILD-COMMIT: " + "a" * 40 + "\n")

    def download_provider(self, url, destination):
        if url == "https://github.com/Questie/QuestieDB/releases/latest/download/release.json":
            Path(destination).write_text(json.dumps(self.provider_manifest), encoding="utf-8")
        elif url == "https://github.com/Questie/QuestieDB/releases/latest/download/QuestieDB-1.0.0-all.zip":
            shutil.copyfile(self.provider_zip, destination)
        elif url == "https://github.com/Questie/QuestieTrace/releases/latest/download/release.json":
            Path(destination).write_text(json.dumps(self.trace_manifest), encoding="utf-8")
        elif url == "https://github.com/Questie/QuestieTrace/releases/latest/download/QuestieTrace-v1.10.0.zip":
            shutil.copyfile(self.trace_zip, destination)
        else:
            self.fail("Unexpected download: " + url)

    def run_build(self, *arguments, directory="v11.38.0", selection=("-c",)):
        with patch.object(build.sys, "argv", ["build.py", *selection, *arguments]):
            build.main()
        output = self.root / "releases" / directory
        manifest = json.loads((output / "release.json").read_text())
        self.assertEqual({"release.json", manifest["releases"][0]["filename"]}, {p.name for p in output.iterdir()})
        return output, manifest

    def test_release_uses_toc_version_without_needing_a_matching_git_tag(self):
        for name in [toc for group in build.allTocs.values() for toc in group]:
            path = self.root / name
            path.write_text(path.read_text().replace("11.38.0", "12.0.0"))
        _, manifest = self.run_build("--bundled", "-r", directory="v12.0.0")
        self.assertEqual("Questie-v12.0.0+v1.0.0.zip", manifest["releases"][0]["filename"])
        self.assertEqual("12.0.0", manifest["questie"]["version"])

    def test_invalid_release_versions_fail_before_replacing_output_or_downloading(self):
        path = self.root / build.tocs[2]
        for version_lines in ("", "## Version: v12.0.0\n", "## Version: 12.0.0\n",
                              "## Version: 11.38.0\n## Version: 11.38.0\n"):
            with self.subTest(version_lines=version_lines):
                path.write_text("## X-QuestieDB-Contract: 2\n" + version_lines)
                with patch.object(build.shutil, "rmtree") as remove:
                    with self.assertRaises(ValueError):
                        self.run_build("--bundled", "-r")
                    remove.assert_not_called()
                self.downloads.assert_not_called()

    def test_standalone_has_matching_metadata_without_a_provider_download(self):
        output, manifest = self.run_build("--standalone", "-r")
        self.downloads.assert_not_called()
        self.assertEqual({"releases", "questie"}, set(manifest))
        self.assertEqual("11.38.0", manifest["questie"]["version"])
        self.assertEqual("e" * 40, manifest["questie"]["producerCommit"])
        self.assertEqual(self.questie_entries, manifest["questie"]["changelog"])
        release = manifest["releases"][0]
        self.assertEqual("Questie-v11.38.0.zip", release["filename"])
        self.assertEqual([{"flavor": "classic", "interface": 11508},
                          {"flavor": "classic", "interface": 11509}], release["metadata"])
        with zipfile.ZipFile(output / release["filename"]) as archive:
            names = archive.namelist()
            self.assertEqual({"Questie"}, {name.split("/")[0] for name in names})
            self.assertIn("Questie/" + build.tocs[1], names)
            self.assertNotIn("Questie/" + build.tocs[2], names)
            self.assertFalse(any(name.startswith("QuestieDB/") for name in names))

    def test_polygon_runtime_files_are_packaged_but_adjacent_tests_are_not(self):
        (self.root / "Modules/Map/Polygon").mkdir(parents=True)
        for name in ("PolygonGeometry", "PolygonRenderer", "PolygonRenderCache", "PolygonNudging", "QuestiePolygon"):
            (self.root / f"Modules/Map/Polygon/{name}.lua").write_text("return {}\n", encoding="utf-8")
            (self.root / f"Modules/Map/Polygon/{name}.test.lua").write_text("error('test-only')\n", encoding="utf-8")

        output, manifest = self.run_build("--standalone", "-r")

        with zipfile.ZipFile(output / manifest["releases"][0]["filename"]) as archive:
            for name in ("PolygonGeometry", "PolygonRenderer", "PolygonRenderCache", "PolygonNudging", "QuestiePolygon"):
                self.assertEqual(b"return {}\n", archive.read(f"Modules/Map/Polygon/{name}.lua"))
                self.assertNotIn(f"Modules/Map/Polygon/{name}.test.lua", archive.namelist())
        self.downloads.assert_not_called()

    def test_standalone_is_default_without_a_provider_download(self):
        output, manifest = self.run_build("-r")
        self.downloads.assert_not_called()
        self.assertEqual({"releases", "questie"}, set(manifest))
        filename = manifest["releases"][0]["filename"]
        self.assertEqual("Questie-v11.38.0.zip", filename)
        with zipfile.ZipFile(output / filename) as archive:
            names = archive.namelist()
            self.assertEqual({"Questie"}, {name.split("/")[0] for name in names})
            self.assertIn("Questie/" + build.tocs[1], names)
            self.assertFalse(any(name.startswith("QuestieDB/") for name in names))

    def test_bundled_preserves_the_complete_provider_section(self):
        output, manifest = self.run_build("--bundled", "-r")
        self.assertEqual(self.database, manifest["questiedb"])
        self.assertEqual("11.38.0", manifest["questie"]["version"])
        filename = manifest["releases"][0]["filename"]
        self.assertEqual("Questie-v11.38.0+v1.0.0.zip", filename)
        with zipfile.ZipFile(output / filename) as archive:
            roots = {name.split("/")[0] for name in archive.namelist()}
            self.assertEqual({"Questie", "QuestieDB", "QuestieTrace"}, roots)
        self.assertEqual(4, self.downloads.call_count)

    def test_should_bundle_the_latest_questietrace_release_and_keep_its_section(self):
        output, manifest = self.run_build("--bundled", "-r")
        self.assertEqual(self.trace, manifest["questietrace"])
        self.assertEqual("Questie-v11.38.0+v1.0.0.zip", manifest["releases"][0]["filename"])
        with zipfile.ZipFile(output / manifest["releases"][0]["filename"]) as archive:
            self.assertEqual("## Version: 1.10.0\n", archive.read("QuestieTrace/QuestieTrace-Classic.toc").decode())

    def test_should_not_bundle_questietrace_in_standalone_builds(self):
        _, manifest = self.run_build("--standalone", "-r")
        self.assertNotIn("questietrace", manifest)
        self.downloads.assert_not_called()

    def test_should_reject_a_questietrace_archive_that_does_not_match_its_manifest(self):
        archive = self.trace["artifacts"][0]
        for field, value in (("sha256", "f" * 64), ("bytes", 1)):
            with self.subTest(field=field), patch.dict(archive, {field: value}):
                with self.assertRaisesRegex(ValueError, "QuestieTrace archive checksum or size"):
                    self.run_build("--bundled", "-r")
                self.assertFalse((self.root / "releases/v11.38.0/release.json").exists())

    def test_should_reject_a_questietrace_manifest_without_exactly_one_artifact(self):
        archive = self.trace["artifacts"][0]
        for artifacts in ([], [archive, archive]):
            with self.subTest(artifacts=artifacts):
                self.trace["artifacts"] = artifacts
                with self.assertRaisesRegex(ValueError, "exactly one QuestieTrace artifact"):
                    self.run_build("--bundled", "-r")

    def test_should_reject_a_questietrace_archive_with_any_toc_differing_from_its_manifest(self):
        with zipfile.ZipFile(self.trace_zip, "w") as archive:
            archive.writestr("QuestieTrace/QuestieTrace-Classic.toc", "## Version: 1.10.0\n")
            archive.writestr("QuestieTrace/QuestieTrace-Forever.toc", "## Version: 1.9.2\n")
        self.trace["artifacts"][0].update(bytes=self.trace_zip.stat().st_size,
                                          sha256=hashlib.sha256(self.trace_zip.read_bytes()).hexdigest())
        with self.assertRaisesRegex(ValueError, "QuestieTrace TOC does not match"):
            self.run_build("--bundled", "-r")

    def test_should_reject_a_questietrace_archive_whose_toc_differs_from_its_manifest(self):
        self.trace["version"] = "1.11.0"
        with self.assertRaisesRegex(ValueError, "QuestieTrace TOC does not match"):
            self.run_build("--bundled", "-r")

    def test_bundled_prerelease_names_zip_without_changing_component_versions(self):
        source_toc = (self.root / build.tocs[1]).read_text()
        _, stable = self.run_build("--bundled", "--release")
        output, manifest = self.run_build("--bundled", "--prerelease")
        filename = manifest["releases"][0]["filename"]
        self.assertEqual("Questie-v11.38.0-pre.eeeeeee+v1.0.0.zip", filename)
        self.assertEqual(stable["questie"], manifest["questie"])
        self.assertEqual(stable["questiedb"], manifest["questiedb"])
        self.assertEqual(source_toc, (self.root / build.tocs[1]).read_text())
        with zipfile.ZipFile(output / filename) as archive:
            self.assertIn("## Version: 11.38.0\n", archive.read("Questie/" + build.tocs[1]).decode())
            self.assertIn("## Version: 1.0.0\n", archive.read("QuestieDB/" + build.dbTocs[1]).decode())

    def test_prerelease_short_flag_matches_long_flag(self):
        _, short = self.run_build("--bundled", "-pr")
        _, long = self.run_build("--bundled", "--prerelease")
        self.assertEqual(short, long)
        self.assertEqual("Questie-v11.38.0-pre.eeeeeee+v1.0.0.zip", short["releases"][0]["filename"])

    def test_standalone_prerelease_names_zip_without_downloading_provider(self):
        output, manifest = self.run_build("--standalone", "--prerelease")
        filename = manifest["releases"][0]["filename"]
        self.assertEqual("Questie-v11.38.0-pre.eeeeeee.zip", filename)
        self.assertEqual("11.38.0", manifest["questie"]["version"])
        self.downloads.assert_not_called()
        with zipfile.ZipFile(output / filename) as archive:
            self.assertIn("Questie/" + build.tocs[1], archive.namelist())

    def test_all_flavors_advertise_every_declared_interface(self):
        output, manifest = self.run_build("--bundled", "--all", "-r")
        expected = [{"flavor": flavor, "interface": interface}
                    for flavor in ("classic", "bcc", "wrath", "cata", "mists", "forever")
                    for interface in (11508, 11509)]
        self.assertEqual(expected, manifest["releases"][0]["metadata"])
        with zipfile.ZipFile(output / manifest["releases"][0]["filename"]) as archive:
            for toc in [toc for group in build.allTocs.values() for toc in group]:
                self.assertIn("Questie/" + toc, archive.namelist())

    def test_default_selection_excludes_cata_even_after_an_all_flavor_build(self):
        for selection, expected_flavors in (
            ((), ["classic", "bcc", "wrath", "mists", "forever"]),
            (("--all",), ["classic", "bcc", "wrath", "cata", "mists", "forever"]),
            ((), ["classic", "bcc", "wrath", "mists", "forever"]),
        ):
            with self.subTest(selection=selection):
                output, manifest = self.run_build("--standalone", "-r", selection=selection)
                expected_metadata = [{"flavor": flavor, "interface": interface}
                                     for flavor in expected_flavors for interface in (11508, 11509)]
                self.assertEqual(expected_metadata, manifest["releases"][0]["metadata"])
                with zipfile.ZipFile(output / manifest["releases"][0]["filename"]) as archive:
                    self.assertEqual("cata" in expected_flavors, "Questie/Questie_Cata.toc" in archive.namelist())
        self.downloads.assert_not_called()

    def test_expansion_aliases_select_matching_tocs_and_metadata(self):
        cases = (
            (("-c", "--classic"), "Vanilla", "classic"),
            (("-t", "--tbc"), "TBC", "bcc"),
            (("-w", "--wotlk"), "Wrath", "wrath"),
            (("-ca", "--cata"), "Cata", "cata"),
            (("-m", "--mop"), "Mists", "mists"),
        )
        for flags, suffix, flavor in cases:
            for flag in flags:
                with self.subTest(flag=flag):
                    output, manifest = self.run_build("--standalone", "-r", selection=(flag, flag))
                    release = manifest["releases"][0]
                    self.assertEqual([
                        {"flavor": flavor, "interface": 11508},
                        {"flavor": flavor, "interface": 11509},
                    ], release["metadata"])
                    with zipfile.ZipFile(output / release["filename"]) as archive:
                        packaged_tocs = [name for name in archive.namelist() if name.endswith(".toc")]
                        self.assertEqual([f"Questie/Questie_{suffix}.toc"], packaged_tocs)
        self.downloads.assert_not_called()

    def test_forever_build_ships_forever_toc(self):
        output, manifest = self.run_build("--standalone", "-r", selection=("--forever",))
        with zipfile.ZipFile(output / manifest["releases"][0]["filename"]) as archive:
            packaged_tocs = sorted(name for name in archive.namelist() if name.endswith(".toc"))
        self.assertEqual(["Questie/Questie_Forever.toc"], packaged_tocs)

    def test_flat_provider_manifest_is_not_silently_accepted(self):
        self.provider_manifest = self.database
        with self.assertRaisesRegex(KeyError, "questiedb"):
            self.run_build("--bundled", "-r")
        self.assertEqual(1, self.downloads.call_count)

    def test_modes_preserve_development_naming_and_explicit_versions(self):
        for mode, db_suffix in (("--standalone", ""), ("--bundled", "+v1.0.0-aaaaaaaaa")):
            with self.subTest(mode=mode):
                directory = "v11.38.0-abc123def-staticdb-cd"
                _, manifest = self.run_build(mode, directory=directory)
                self.assertEqual(f"Questie-{directory}{db_suffix}.zip", manifest["releases"][0]["filename"])
                output, manifest = self.run_build(mode, "-r", "-v", "v12.0.0.alpha0", directory="v12.0.0.alpha0")
                self.assertEqual("v12.0.0.alpha0", manifest["questie"]["version"])
                with zipfile.ZipFile(output / manifest["releases"][0]["filename"]) as archive:
                    self.assertIn("## Version: v12.0.0.alpha0\n", archive.read("Questie/" + build.tocs[1]).decode())

    def test_database_update_does_not_change_questie_metadata(self):
        _, first = self.run_build("--standalone", "-r")
        self.database["version"] = "1.0.1"
        self.write_provider_zip("1.0.1")
        self.database["artifacts"][0].update(bytes=self.provider_zip.stat().st_size,
            sha256=hashlib.sha256(self.provider_zip.read_bytes()).hexdigest())
        _, bundled = self.run_build("--bundled", "-r")
        self.assertEqual(first["questie"], bundled["questie"])
        self.assertEqual("1.0.1", bundled["questiedb"]["version"])

    def test_mode_aliases_and_repeated_flags_select_the_same_package(self):
        for flags, has_database in (
            (("-s",), False),
            (("--standalone", "-s", "-s"), False),
            (("-b",), True),
            (("--bundled", "-b", "-b"), True),
        ):
            with self.subTest(flags=flags):
                self.downloads.reset_mock()
                output, manifest = self.run_build(*flags, "-r")
                self.assertEqual(has_database, "questiedb" in manifest)
                self.assertEqual(4 if has_database else 0, self.downloads.call_count)
                filename = "Questie-v11.38.0+v1.0.0.zip" if has_database else "Questie-v11.38.0.zip"
                self.assertEqual(filename, manifest["releases"][0]["filename"])
                with zipfile.ZipFile(output / filename) as archive:
                    self.assertEqual(has_database, any(name.startswith("QuestieDB/") for name in archive.namelist()))

    def test_version_argument_is_not_interpreted_as_a_mode_flag(self):
        _, manifest = self.run_build("-r", "-v", "-b", directory="-b")
        self.assertEqual("-b", manifest["questie"]["version"])
        self.assertNotIn("questiedb", manifest)
        self.downloads.assert_not_called()

    def test_conflicting_modes_do_not_delete_existing_output(self):
        for standalone in ("-s", "--standalone"):
            for bundled in ("-b", "--bundled"):
                for flags in ((standalone, bundled), (bundled, standalone)):
                    with self.subTest(flags=flags), patch.object(build.sys, "argv", ["build.py", *flags]):
                        with patch.object(build.shutil, "rmtree") as remove:
                            with self.assertRaisesRegex(ValueError, "either"):
                                build.main()
                            remove.assert_not_called()
        self.downloads.assert_not_called()

    def test_selected_archive_must_be_unambiguous_before_download(self):
        archive = self.database["artifacts"][0]
        for artifacts in ([], [archive, archive]):
            with self.subTest(artifacts=artifacts):
                self.database["artifacts"] = artifacts
                self.downloads.reset_mock()
                with self.assertRaisesRegex(ValueError, "exactly one QuestieDB 'All' flavor"):
                    self.run_build("--bundled", "-r")
                self.assertEqual(1, self.downloads.call_count)

    def test_checksum_or_size_mismatch_is_rejected_before_extraction_or_packaging(self):
        archive = self.database["artifacts"][0]
        for field, value in (("sha256", "f" * 64), ("sha256", "not-a-checksum"), ("bytes", 1)):
            with self.subTest(field=field, value=value), patch.dict(archive, {field: value}):
                with patch.object(build.shutil, "unpack_archive") as extract:
                    with self.assertRaisesRegex(ValueError, "checksum or size"):
                        self.run_build("--bundled", "-r")
                    extract.assert_not_called()
                self.assertFalse((self.root / "releases/v11.38.0/release.json").exists())

    def test_packaged_toc_must_agree_with_manifest_producer(self):
        self.database["producerCommit"] = "d" * 40
        with self.assertRaisesRegex(ValueError, "TOC does not match"):
            self.run_build("--bundled", "-r")

    def test_notes_use_copied_metadata_after_latest_changes(self):
        _, retained = self.run_build("--bundled", "-r")
        self.database["version"] = "9.0.0"
        self.database["changelog"][0]["text"] = "An unrelated later release."
        notes = changelog.get_addon_changelog("QuestieDB", retained["questiedb"])
        self.assertIn("## QuestieDB 1.0.0", notes)
        self.assertIn("Correct quest prerequisites.", notes)
        self.assertNotIn("An unrelated later release", notes)
        self.assertEqual(4, self.downloads.call_count)

    def test_failed_packaging_does_not_write_success_metadata(self):
        with patch.object(build.shutil, "make_archive", side_effect=OSError("archive failed")):
            with self.assertRaisesRegex(OSError, "archive failed"):
                self.run_build("-r")
        self.assertFalse((self.root / "releases/v11.38.0/release.json").exists())


if __name__ == "__main__":
    unittest.main()
