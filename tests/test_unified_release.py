import json
import hashlib
import re
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools" / "release"))
from unified import (GitHub, Run, WORKFLOWS, FILES, CHECKSUM_FILES, archive_ok,
                     digest, parse_sums, validate_catalog, select_triple, publish,
                     public_assets_ok)

A, B, C = "a"*40, "b"*40, "c"*40

def builtin_manifest(sha):
    return {"schema":1, "commit":sha, "characters":[{"id":"test_char", "sha256":"a"*64,
            "size":123, "file":"test_char.CHA", "startup_index_sha256":"b"*64}], "rejected":[]}

def triples(sha, num):
    return {k: Run(sha, num, num+123, f"2026-12-26T00:{num:02d}:00Z", p+"-"+str(num))
            for k, (_,p) in WORKFLOWS.items()}

class FakeGitHub:
    repo = "kina155000-del/motor-peleas"
    def __init__(self):
        self.groups = {k:[] for k in WORKFLOWS}
        self.metadata, self.tags, self.payloads = {}, {}, {}
        self.main = C
        self.empty = set()
        self.live = None
        self.promotion = False
        self.uploads = []
        self.corrupt_name = None
        self.omit_name = None
        self.no_digest = False
        self.before_promotion_sha = None
        self.creates = []
        self.notes = {}
        self.delay_draft = 0
        self.delay_assets = 0
        self.delay_public = 0
        self.pending_draft = 0
        self.pending_assets = 0
        self.pending_public = 0
        self.public_on_create = False
        self.wrong_tag_on_create = False

    def ancestor(self, older, newer):
        return [A,B,C].index(older) <= [A,B,C].index(newer)
    def main_sha(self): return self.main
    def catalog_files(self, sha): return {} if sha in self.empty else {"test_char.CHA":123}
    def latest(self): return self.metadata[self.live] if self.live else None
    def tag_sha(self, tag): return self.tags.get(tag)
    def release(self, tag):
        release = self.metadata.get(tag)
        if tag.startswith("release-") and release is not None:
            if self.pending_draft:
                self.pending_draft -= 1
                return None
            if self.pending_assets:
                self.pending_assets -= 1
                return dict(release, assets=release["assets"][:-1])
            if self.pending_public:
                self.pending_public -= 1
                return dict(release, draft=True)
        return release
    def runs(self, workflow, prefix):
        return next(self.groups[k] for k, spec in WORKFLOWS.items() if spec == (workflow,prefix))
    def install(self, triple):
        for k,r in triple.items():
            self.groups[k].append(r)
            self.tags[r.tag] = r.sha
            paths = {}
            for name in FILES[k]:
                paths[name] = json.dumps(builtin_manifest(r.sha)).encode() if name == "Catalogo-Incluido.json" else (r.tag+" "+name).encode()
            import hashlib
            paths[CHECKSUM_FILES[k]] = "".join(hashlib.sha256(data).hexdigest()+"  "+n+"\n" for n,data in paths.items()).encode()
            self.payloads[r.tag] = paths
            self.metadata[r.tag] = self.make_release(r.tag, paths, False)
    @staticmethod
    def make_release(tag, paths, draft):
        import hashlib
        return {"id":tag,"tag_name":tag,"draft":draft,"prerelease":False,
                "assets":[{"name":n,"size":len(d),"state":"uploaded","digest":"sha256:"+hashlib.sha256(d).hexdigest()} for n,d in paths.items()]}
    def api(self, endpoint, *args, **kwargs):
        if endpoint == "git/refs":
            ref = next(v for v in args if v.startswith("ref=")).split("/")[-1]
            sha = next(v for v in args if v.startswith("sha=")).split("=")[1]
            self.tags[ref] = sha
            return {}
        raise AssertionError(endpoint)
    def gh(self, *args, **kwargs):
        assert args[0] == "release"
        tag = args[2]
        if args[1] == "download":
            dest = Path(args[args.index("--dir")+1])
            for i,arg in enumerate(args):
                if arg == "--pattern":
                    name = args[i+1]
                    data = self.payloads[tag][name]
                    if self.corrupt_name == name:
                        data += b"unexpected"
                    (dest/name).write_bytes(data)
        elif args[1] == "create":
            assert "--draft" in args and "--latest=false" in args and "--verify-tag" in args
            self.creates.append(tag)
            self.notes[tag]=Path(args[args.index("--notes-file")+1]).read_text()
            self.payloads[tag] = {}
            self.metadata[tag] = self.make_release(tag, {}, not self.public_on_create)
            self.pending_draft = self.delay_draft
            if self.wrong_tag_on_create:
                self.tags[tag] = A
        elif args[1] == "upload":
            assert self.metadata[tag]["draft"]
            for filename in args[args.index("--clobber")+1:]:
                path = Path(filename)
                if self.omit_name != path.name:
                    self.payloads[tag][path.name] = path.read_bytes()
            self.metadata[tag] = self.make_release(tag, self.payloads[tag], True)
            if self.no_digest:
                for asset in self.metadata[tag]["assets"]: asset["digest"] = None
            if self.before_promotion_sha is not None:
                self.live = "newer"
                self.tags["newer"] = self.before_promotion_sha
                self.metadata["newer"] = self.make_release("newer", {}, False)
            self.uploads.append(tag)
            self.pending_assets = self.delay_assets
        elif args[1] == "edit":
            assert "--draft=false" in args and "--latest" in args
            self.metadata[tag]["draft"] = False
            self.live = tag
            self.promotion = True
            self.pending_public = self.delay_public
        else:
            raise AssertionError(args)

class UnifiedTests(unittest.TestCase):
    def setUp(self):
        sleep_patcher = patch("unified.time.sleep")
        self.sleep = sleep_patcher.start()
        self.addCleanup(sleep_patcher.stop)

    def test_delayed_draft_and_assets_visibility_only_retries_reads(self):
        gh=FakeGitHub(); t=triples(B,2);gh.install(t)
        gh.delay_draft=2;gh.delay_assets=3;gh.delay_public=1
        publish(gh,t)
        self.assertTrue(gh.promotion)
        self.assertEqual(gh.creates,["release-2"])
        self.assertEqual(gh.uploads,["release-2"])
        self.assertEqual(self.sleep.call_count,6)

    def test_draft_never_visible_fails_without_duplicate_create(self):
        gh=FakeGitHub();t=triples(B,2);gh.install(t);gh.delay_draft=100
        with self.assertRaisesRegex(ValueError,"No hay borrador seguro"):
            publish(gh,t)
        self.assertEqual(gh.creates,["release-2"])
        self.assertEqual(gh.uploads,[])
        self.assertFalse(gh.promotion)

    def test_public_release_seen_before_upload_is_never_mutated(self):
        gh=FakeGitHub();t=triples(B,2);gh.install(t);gh.public_on_create=True
        with self.assertRaisesRegex(ValueError,"ya es pública"):
            publish(gh,t)
        self.assertEqual(gh.uploads,[])
        self.assertFalse(gh.promotion)

    def test_tag_changed_after_create_is_never_mutated(self):
        gh=FakeGitHub();t=triples(B,2);gh.install(t);gh.wrong_tag_on_create=True
        with self.assertRaisesRegex(ValueError,"commit esperado"):
            publish(gh,t)
        self.assertEqual(gh.uploads,[])
        self.assertFalse(gh.promotion)

    def test_short_names_every_platform(self):
        self.assertEqual(set(FILES["bundle"].values()), {
            "FightCha-cha.apk","FightCha-lite-cha.apk","FightCha-tv-cha.apk",
            "FightCha-Frt-cha.apk","FightCha-win-cha.zip","FightCha-lin-cha.zip",
            "Catalogo-Incluido.json"})
        self.assertEqual(set(FILES["normal"].values()), {
            "FightCha.apk","FightCha-lite.apk","FightCha-tv.apk","FightCha-Frt.apk",
            "FightCha-win.zip","FightCha-lin.zip","FightCha-editor-win.zip",
            "FightCha-audio-win.zip","FightCha-IA-win.zip",
            "FightCha.apk.index.json","FightCha-lite.apk.index.json"})
        self.assertEqual(FILES["web"]["FightClash-Web.zip"],"FightCha-web.zip")
    def test_no_cross_commit_mixture(self):
        gh=FakeGitHub(); gh.install({"normal": triples(A,1)["normal"],
            "bundle":triples(B,2)["bundle"],"web":triples(C,3)["web"]})
        self.assertIsNone(select_triple(gh,None,C))
    def test_latest_complete_ancestor_despite_late_rerun(self):
        gh=FakeGitHub()
        a,b,c=triples(A,5),triples(B,4),triples(C,6)
        gh.install(a);gh.install(b);gh.install({"normal":c["normal"],"web":c["web"]})
        self.assertEqual(select_triple(gh,None,C),b)
        gh.install({"bundle":c["bundle"]})
        self.assertEqual(select_triple(gh,None,C),c)
    def test_incomplete_or_skipped_archival_release_does_not_publish(self):
        gh=FakeGitHub(); t=triples(A,1);gh.install(t)
        gh.metadata[t["bundle"].tag]["draft"]=True
        self.assertIsNone(select_triple(gh,None,C))
        gh.metadata[t["bundle"].tag]["draft"]=False
        gh.metadata[t["bundle"].tag]["assets"].pop()
        self.assertIsNone(select_triple(gh,None,C))
    def test_wrong_tagged_commit_rejected(self):
        gh=FakeGitHub(); t=triples(A,1);gh.install(t);gh.tags[t["bundle"].tag]=B
        with self.assertRaises(ValueError): select_triple(gh,None,C)
    def test_older_build_not_selected(self):
        gh=FakeGitHub(); gh.install(triples(A,1))
        self.assertIsNone(select_triple(gh,B,C))
    def test_checksum_strict(self):
        self.assertEqual(parse_sums("a"*64+"  file.zip\n"),{"file.zip":"a"*64})
        for bad in ("/etc/passwd","../file","foo/bar","..",""):
            with self.assertRaises(ValueError): parse_sums("a"*64+"  "+bad)
        with self.assertRaises(ValueError): parse_sums(("a"*64+"  f.zip\n")*2)
    def test_manifest_exact_and_unique(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp)/"c.json"; data=builtin_manifest(A);p.write_text(json.dumps(data))
            self.assertEqual(validate_catalog(p,A),(1,0))
            with self.assertRaises(ValueError):validate_catalog(p,B)
            data["characters"]*=2;p.write_text(json.dumps(data))
            with self.assertRaises(ValueError):validate_catalog(p,A)
    def test_publish_all_bytes_atomically(self):
        gh=FakeGitHub(); t=triples(B,2);gh.install(t)
        before={tag:dict(data) for tag,data in gh.payloads.items()}
        publish(gh,t)
        self.assertTrue(gh.promotion)
        tag="release-2"; self.assertEqual(gh.live,tag)
        self.assertEqual(gh.tag_sha(tag),B)
        for kind,run in t.items():
            for source,target in FILES[kind].items():
                self.assertEqual(gh.payloads[tag][target],before[run.tag][source])
            self.assertEqual(gh.payloads[run.tag],before[run.tag])
        expected={v for group in FILES.values() for v in group.values()} | {"SHA256SUMS.txt","Compilacion.json"}
        self.assertEqual(set(gh.payloads[tag]),expected)
        provenance=json.loads(gh.payloads[tag]["Compilacion.json"])
        self.assertEqual(provenance["commit"],B)
        self.assertEqual(provenance["included_characters"],1)
        marker=json.loads(re.search(r"<!-- FIGHTCLASH_UPDATE_V1 (.*?) -->",gh.notes[tag]).group(1))
        self.assertEqual(marker["commit"],B)
        self.assertEqual(marker["runs"],{k:v.number for k,v in t.items()})
        for name,record in marker["files"].items():
            self.assertEqual(record,{"sha256":hashlib.sha256(gh.payloads[tag][name]).hexdigest(),"size":len(gh.payloads[tag][name])})
        self.assertEqual(len(parse_sums(gh.payloads[tag]["SHA256SUMS.txt"].decode())),len(expected)-1)
        publish(gh,t)
        self.assertEqual(gh.uploads,[tag])
    def test_catalog_genuinely_empty_releases_normal_and_web(self):
        gh=FakeGitHub();gh.empty.add(B)
        t=triples(B,2); del t["bundle"]; gh.install(t)
        self.assertEqual(select_triple(gh,None,C),t)
        publish(gh,t)
        self.assertTrue(gh.promotion)
        self.assertFalse(any("-cha." in name for name in gh.payloads["release-2"]))
        manifest=json.loads(gh.payloads["release-2"]["Catalogo-Incluido.json"])
        self.assertEqual(manifest,{"schema":1,"commit":B,"characters":[],"rejected":[]})
    def test_nonempty_catalog_cannot_publish_partial_even_direct_call(self):
        gh=FakeGitHub();t=triples(B,2);del t["bundle"];gh.install(t)
        self.assertIsNone(select_triple(gh,None,C))
        with self.assertRaises(ValueError): publish(gh,t)
        self.assertFalse(gh.promotion)
    def test_manifest_matches_actual_source_file_size(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp)/"c.json";p.write_text(json.dumps(builtin_manifest(A)))
            self.assertEqual(validate_catalog(p,A,{"test_char.CHA":123}),(1,0))
            with self.assertRaises(ValueError):validate_catalog(p,A,{"test_char.CHA":124})
            with self.assertRaises(ValueError):validate_catalog(p,A,{"other.CHA":123})
    def test_corrupted_download_never_promoted(self):
        gh=FakeGitHub(); t=triples(B,2);gh.install(t);gh.corrupt_name="FightClash.apk"
        with self.assertRaises(ValueError):publish(gh,t)
        self.assertFalse(gh.promotion);self.assertIsNone(gh.live)
    def test_partial_upload_never_promoted_then_resumable(self):
        gh=FakeGitHub(); t=triples(B,2);gh.install(t);gh.omit_name="FightCha-cha.apk"
        with self.assertRaises(ValueError):publish(gh,t)
        self.assertFalse(gh.promotion);self.assertTrue(gh.metadata["release-2"]["draft"])
        gh.omit_name=None;publish(gh,t);self.assertTrue(gh.promotion)
    def test_superseded_during_upload_never_promoted(self):
        gh=FakeGitHub(); t=triples(B,2);gh.install(t);gh.before_promotion_sha=C
        publish(gh,t)
        self.assertFalse(gh.promotion);self.assertTrue(gh.metadata["release-2"]["draft"])
        self.assertEqual(gh.live,"newer")
    def test_missing_digest_uses_roundtrip(self):
        gh=FakeGitHub(); t=triples(B,2);gh.install(t);gh.no_digest=True
        publish(gh,t);self.assertTrue(gh.promotion)
    def test_wrong_remote_digest_or_length_denied(self):
        rel={"assets":[{"name":"a","size":2,"digest":"sha256:"+"a"*64}]}
        self.assertTrue(public_assets_ok(rel,{"a":("a"*64,2)}))
        self.assertFalse(public_assets_ok(rel,{"a":("b"*64,2)}))
        self.assertFalse(public_assets_ok(rel,{"a":("a"*64,3)}))

if __name__ == "__main__":
    unittest.main()
