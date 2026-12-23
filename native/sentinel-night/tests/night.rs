use serde_json::{Value, json};
use std::{
    env, fs,
    os::unix::fs::PermissionsExt,
    path::{Path, PathBuf},
    process::Command,
};

struct Night(PathBuf);

fn write(path: &Path, content: &str) {
    fs::create_dir_all(path.parent().unwrap()).unwrap();
    fs::write(path, content).unwrap();
}

fn script(path: &Path, content: &str) {
    write(
        path,
        &format!("#!/usr/bin/env bash\nset -euo pipefail\n{content}\n"),
    );
    fs::set_permissions(path, fs::Permissions::from_mode(0o700)).unwrap();
}

const SWEEP: &str = r#"
root=$(dirname "$0")
run=$root/current
v=${2%/config/quickshell/mugen-shell}
id=${v##*/}
pre=$id
if [[ $id == R1 || $id == R2 ]]; then pre=R0; fi
[[ $3 == "$run/prefix-$pre" && $4 == "$v/native/target/release" && $5 == 7 && $6 == 1 && $7 == idle ]]
echo "$id" >> "$root/order"
dest=$run/evidence/bench/$1/$7.$(date +%s%N).ok
mkdir -p "$dest"
cp "$v/id.json" "$dest/identity.json"
if [[ -e $root/cut ]]; then kill -TERM "$PPID"; exit 1; fi
if [[ -e $root/wrong ]]; then
  sed -i 's/"lilith":"/"lilith":"wrong/' "$dest/identity.json"
fi
if [[ -e $root/drift ]]; then echo bad >> "$2/shell.qml"; fi
cpu=100
if [[ $id == R2 || $id == R3 ]]; then cpu=150; fi
printf '{"schema":"night-1","scenario":"%s","seconds":%s,"identity":%s,"metrics":{"cpu":%s}}' \
  "$7" "$5" "$(cat "$dest/identity.json")" "$cpu" > "$dest/result.json"
"#;

fn sha(p: &Path) -> String {
    let output = Command::new("sha256sum").arg(p).output().unwrap();
    String::from_utf8(output.stdout).unwrap()[..64].into()
}

impl Night {
    fn new(last: usize) -> Self {
        let tmp = Command::new("mktemp")
            .args(["-d", "-t", "sentinel-night.XXXXXXXX"])
            .output()
            .unwrap();
        assert!(tmp.status.success());
        let n = PathBuf::from(String::from_utf8(tmp.stdout).unwrap().trim())
            .canonicalize()
            .unwrap();
        write(&n.join("PLAN.md"), "");
        script(&n.join("bench"), "exit 1");
        script(&n.join("idtree"), r#"cat "$1/source""#);
        script(&n.join("sweep"), SWEEP);
        let run = n.join("current");
        for tool in ["plock", "vinput"] {
            write(
                &run.join(format!(
                    "R0/tests/lilith/clients/{tool}/target/release/{tool}"
                )),
                "body",
            );
        }
        for i in 0..=last {
            let name = format!("R{i}");
            let tree = run.join(&name);
            let shell = tree.join("config/quickshell/mugen-shell");
            write(&shell.join("shell.qml"), "body");
            write(&tree.join("source"), "body");
            let h = sha(&tree.join("source"));
            write(&tree.join("manifest"), &format!("{h}  ./shell.qml\n"));
            for tool in [
                "mugen-audio",
                "mugen-caffeine",
                "lilithctl",
                "mugen-sentinel",
            ] {
                write(&tree.join("native/target/release").join(tool), "body");
            }
            let mut s = json!({"schema":"night-stage-1","id":name,"parent":format!("R{}",i.saturating_sub(1)),
                "tree":tree,"tree_sha256":h,"scenarios":["idle"],"state":"en curso","pending":["física: retorno"]});
            if i != 1 && i != 2 {
                let prefix = run.join(format!("prefix-{name}"));
                write(&prefix.join("bin/lilith"), "body");
                write(&prefix.join("lib/libwlroots-0.19.so"), "body");
                s["binaries"] = json!({"lilith":h,"wlroots":h});
            }
            write(&run.join(format!("stages/{name}.json")), &s.to_string());
            let id = json!({"shell":shell,"shell_tree":sha(&tree.join("manifest")),"lilith":h,"wlroots":h,
                "quickshell":h,"observer":h,"mugen_audio":h,"cmdline":format!("/usr/bin/quickshell -p {} ",shell.display())});
            write(&tree.join("id.json"), &id.to_string());
        }
        Self(n)
    }
    fn cmd(&self, action: &str) -> Command {
        let mut c = Command::new(env!("CARGO_BIN_EXE_sentinel-night"));
        c.current_dir(self.0.join("current"))
            .args([action, "--json"])
            .env_remove("NIGHT")
            .env("ALLOW_AGENTS", "1")
            .env("SECS", "7")
            .env_remove("LIMIT");
        c
    }
    fn run(&self, action: &str) -> Value {
        let out = self.cmd(action).output().unwrap();
        assert!(
            out.status.success(),
            "{}",
            String::from_utf8_lossy(&out.stderr)
        );
        serde_json::from_slice(&out.stdout).unwrap()
    }
    fn order(&self) -> String {
        fs::read_to_string(self.0.join("order")).unwrap()
    }
}

impl Drop for Night {
    fn drop(&mut self) {
        fs::remove_dir_all(&self.0).unwrap()
    }
}

#[test]
fn compensated_and_interaction() {
    let n = Night::new(4);
    write(
        &n.0.join("current/stages/interactions.json"),
        r#"[["R0","R1","R4","R2"]]"#,
    );
    n.run("replay");
    let d = n.run("report");
    let s = &d["summary"][0];
    assert_eq!(s["first"]["pair"], "R1→R2");
    assert_eq!(s["first"]["delta"], 50.);
    assert_eq!(s["first"]["verdict"], "regresión");
    assert_eq!(s["interactions"][0]["verdict"], "interacción");
    assert!(s["bisect"].as_str().unwrap().contains("no monotónica"));
    assert_eq!(d["pairs"][3]["metrics"]["cpu"]["verdict"], "mejora");
    assert_eq!(
        d["pairs"][4]["metrics"]["cpu"]["verdict"],
        "sin diferencia detectable"
    );
}

#[test]
fn resume_after_interrupt_alternates_and_isolates() {
    let n = Night::new(1);
    assert!(
        n.cmd("replay")
            .env("LIMIT", "3")
            .output()
            .unwrap()
            .status
            .success()
    );
    let r = n.run("report");
    assert_eq!(r["pairs"][0]["missing"], 3);
    assert_eq!(r["pairs"][0]["metrics"]["cpu"]["verdict"], "sin veredicto");
    write(&n.0.join("cut"), "");
    assert!(!n.cmd("replay").output().unwrap().status.success());
    fs::remove_file(n.0.join("cut")).unwrap();
    n.run("replay");
    n.run("replay");
    assert_eq!(n.order(), "R0\nR1\nR1\nR0\nR0\nR0\nR1\n");
    let clean = n.cmd("report").env_remove("ALLOW_AGENTS").output().unwrap();
    assert_eq!(
        serde_json::from_slice::<Value>(&clean.stdout).unwrap()["pairs"][0]["missing"],
        6
    );
}

#[test]
fn wrong_executable() {
    let n = Night::new(1);
    write(&n.0.join("wrong"), "");
    assert!(
        !n.cmd("replay")
            .env("LIMIT", "1")
            .output()
            .unwrap()
            .status
            .success()
    );
    fs::remove_file(n.0.join("wrong")).unwrap();
    let r = n.run("report");
    assert_eq!(r["pairs"][0]["samples"][0][0]["state"], "identidad errónea");
    assert_eq!(r["pairs"][0]["state"], "sin veredicto");
    n.run("replay");
    write(&n.0.join("current/prefix-R0/bin/lilith"), "bad");
    assert_eq!(n.run("report")["pairs"][0]["state"], "sin veredicto");
}

#[test]
fn changed_during_window() {
    let n = Night::new(1);
    write(&n.0.join("drift"), "");
    assert!(
        !n.cmd("replay")
            .env("LIMIT", "1")
            .output()
            .unwrap()
            .status
            .success()
    );
    write(
        &n.0.join("current/R0/config/quickshell/mugen-shell/shell.qml"),
        "body",
    );
    assert_eq!(
        n.run("report")["pairs"][0]["samples"][0][0]["state"],
        "identidad errónea"
    );
}

#[test]
fn status_read_only() {
    let n = Night::new(1);
    let snapshot = || {
        Command::new("bash").current_dir(&n.0).args(["-o","pipefail","-c",
        "find . -printf '%p %m %T@\\n' | sort; find . -type f -print0 | sort -z | xargs -0 sha256sum"]).output().unwrap().stdout
    };
    let before = snapshot();
    let r = n.run("status");
    assert_eq!(before, snapshot());
    assert_eq!(r["physical"][1], "R1 · física: retorno");
    assert_eq!(r["pairs"][0]["missing"], 6);
}

#[test]
fn active_agent() {
    let n = Night::new(1);
    let agent = n.0.join("claude");
    // A link: a fresh copy may still be open for writing in a child of another test.
    std::os::unix::fs::symlink("/usr/bin/sleep", &agent).unwrap();
    let mut child = Command::new(agent).arg("20").spawn().unwrap();
    let rc = n
        .cmd("replay")
        .env_remove("ALLOW_AGENTS")
        .output()
        .unwrap()
        .status
        .code();
    child.kill().unwrap();
    child.wait().unwrap();
    assert_eq!(rc, Some(3));
    assert!(!n.0.join("order").exists());
}
