"""Exercise the real exported Linux executable's restart and rollback path."""
import hashlib,json,os,pathlib,shutil,subprocess,sys,tempfile
def sha(p):
    h=hashlib.sha256()
    with open(p,"rb") as f:
        for block in iter(lambda:f.read(1024*1024),b""):
            h.update(block)
    return h.hexdigest()
def main():
    source=pathlib.Path(sys.argv[1]).resolve()
    meta=json.loads(pathlib.Path("engine_build.json").read_text())
    with tempfile.TemporaryDirectory(prefix="fightclash-self-update-") as tmp:
        root=pathlib.Path(tmp)
        data=root/"data"
        old=root/"install"/"FightClash.x86_64"
        old.parent.mkdir(parents=True)
        old.write_bytes(b"prior Fight Clash installation")
        old_digest=sha(old)
        stage=data/"godot"/"app_userdata"/"Fight Clash"/"engine_downloads"/f"v{meta['number']}-1234"
        stage.mkdir(parents=True)
        new=stage/old.name
        shutil.copy2(source,new)
        new.chmod(0o700)
        (stage/"install.json").write_text(json.dumps({"schema":1,"previous":str(old),"old_pid":2147483647,"old_sha":old_digest,
            "new_sha":sha(new),"number":meta["number"],"commit":meta["commit"],"asset":"FightCha-lin-cha.zip" if meta["kind"]=="bundle" else "FightCha-lin.zip"}))
        (stage.parent.parent/"fixture-user-data.txt").write_text("keep me")
        env=dict(os.environ,XDG_DATA_HOME=str(data))
        result=subprocess.run([str(new),"--headless","--","--fc-apply-update"],env=env,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=90)
        print(result.stdout)
        assert result.returncode==0
        assert sha(old)==sha(source)
        assert sha(old.with_name(old.name+f".previous-{stage.name}"))==old_digest
        assert (stage.parent.parent/"fixture-user-data.txt").read_text()=="keep me"
        assert not (stage/"install.json").exists()
        print("DESKTOP SELF UPDATE OK: original replaced, rollback and player data preserved")

if __name__=="__main__": main()
