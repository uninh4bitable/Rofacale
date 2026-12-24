use super::*;
use std::process::Command;

#[derive(Default, Deserialize, Serialize)]
#[serde(default)]
pub struct Stage {
    schema: String,
    pub id: String,
    pub parent: Option<String>,
    pub plan: String,
    pub state: String,
    pub pending: Vec<String>,
    pub scenarios: Vec<String>,
    tree: PathBuf,
    tree_sha256: String,
    binaries: Hashes,
}

pub type Hashes = BTreeMap<String, String>;

#[derive(Serialize)]
pub struct Variant {
    #[serde(flatten)]
    pub stage: Stage,
    pub prefix: PathBuf,
    pub bin: PathBuf,
    pub shell: PathBuf,
    pub now: Hashes,
    pub errors: Vec<String>,
}

fn digest(cmd: &mut Command) -> String {
    cmd.output()
        .ok()
        .filter(|o| o.status.success())
        .and_then(|o| String::from_utf8(o.stdout).ok())
        .and_then(|s| s.split_whitespace().next().map(String::from))
        .filter(|s| s.len() == 64)
        .unwrap_or_default()
}

pub fn hash(p: &Path) -> String {
    digest(Command::new("sha256sum").arg(p))
}

impl Variant {
    pub fn measure(&self, n: &Path, run: &Path) -> Hashes {
        let mut values = Hashes::new();
        // idtree sorts under the coordinator's locale. bench hashes its QML inside C.UTF-8.
        for locale in ["en_US.UTF-8", "C"] {
            let tree = digest(
                Command::new("bash")
                    .env("LC_ALL", locale)
                    .args(["-o", "pipefail", "-c", r#""$1" "$2" | sha256sum"#, "_"])
                    .arg(n.join("idtree"))
                    .arg(&self.stage.tree),
            );
            if tree == self.stage.tree_sha256 {
                values.insert("tree".into(), tree);
                break;
            }
            values.entry("tree".into()).or_insert(tree);
        }
        if self.stage.binaries.contains_key("quickshell") {
            let home = PathBuf::from(env::var_os("HOME").unwrap_or_default());
            values.insert(
                "quickshell".into(),
                hash(&home.join(".local/opt/mugen-quickshell/current/bin/quickshell")),
            );
        }
        values.insert(
            "shell_tree".into(),
            digest(
                Command::new("bash")
                    .current_dir(&self.shell)
                    .env("LC_ALL", "C.UTF-8")
                    .args([
                        "-o",
                        "pipefail",
                        "-c",
                        "find . -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum",
                    ]),
            ),
        );
        for (key, path) in [
            ("lilith", self.prefix.join("bin/lilith")),
            ("wlroots", self.prefix.join("lib/libwlroots-0.19.so")),
            ("birthday_audio", self.bin.join("birthday-audio")),
            ("birthday_caffeine", self.bin.join("birthday-caffeine")),
            ("lilithctl", self.bin.join("lilithctl")),
            (
                "observer",
                run.join("R0/native/target/release/mugen-sentinel"),
            ),
            (
                "plock",
                run.join("R0/tests/lilith/clients/plock/target/release/plock"),
            ),
            (
                "vinput",
                run.join("R0/tests/lilith/clients/vinput/target/release/vinput"),
            ),
            ("bench", n.join("bench")),
            ("sweep", n.join("sweep")),
        ] {
            values.insert(key.into(), hash(&path));
        }
        values
    }

    fn load(mut stage: Stage, n: &Path, run: &Path, installed: &Hashes) -> Self {
        let mut prefix = run.join(format!("prefix-{}", stage.id));
        if matches!(stage.id.as_str(), "R1" | "R2") && !prefix.exists() {
            prefix = run.join("prefix-R0");
        }
        if prefix == run.join("prefix-R0") {
            for key in ["lilith", "wlroots"] {
                if let Some(value) = installed.get(key) {
                    stage.binaries.entry(key.into()).or_insert(value.clone());
                }
            }
        }
        for key in ["observer", "birthday_audio", "quickshell"] {
            if let Some(value) = installed.get(key) {
                stage.binaries.entry(key.into()).or_insert(value.clone());
            }
        }
        let mut v = Self {
            bin: stage.tree.join("native/target/release"),
            shell: stage.tree.join("config/quickshell/birthday"),
            prefix,
            stage,
            now: Hashes::new(),
            errors: vec![],
        };
        v.now = v.measure(n, run);
        if v.now["tree"] != v.stage.tree_sha256 || !v.shell.join("shell.qml").is_file() {
            v.errors.push("árbol".into());
        }
        for key in ["lilith", "wlroots"] {
            if !v.stage.binaries.contains_key(key) {
                v.errors.push(format!("{key} sin registro"));
            }
        }
        for (key, value) in &v.now {
            if value.is_empty() {
                v.errors.push(key.clone());
            }
        }
        for (key, expected) in &v.stage.binaries {
            if v.now.get(key) != Some(expected) && !v.errors.contains(key) {
                v.errors.push(key.clone());
            }
        }
        v
    }

    pub fn matches(&self, id: &Value) -> bool {
        let shell = self.shell.to_str().unwrap_or_default();
        self.errors.is_empty()
            && id["shell"] == shell
            && id["cmdline"]
                .as_str()
                .is_some_and(|cmd| cmd.trim_end() == format!("/usr/bin/quickshell -p {shell}"))
            && [
                "lilith",
                "wlroots",
                "shell_tree",
                "birthday_audio",
                "observer",
            ]
            .iter()
            .all(|&k| id[k] == self.now[k])
            && id["quickshell"].as_str().is_some_and(|h| {
                h.len() == 64
                    && self
                        .stage
                        .binaries
                        .get("quickshell")
                        .is_none_or(|expected| h == expected)
            })
    }
}

fn installed(run: &Path) -> Hashes {
    let mut out = Hashes::new();
    for line in fs::read_to_string(run.join("installed.sha256"))
        .unwrap_or_default()
        .lines()
    {
        let Some((sha, path)) = line.split_once("  ") else {
            continue;
        };
        let key = match path.rsplit('/').next().unwrap_or_default() {
            "libwlroots-0.19.so" => "wlroots",
            "mugen-sentinel" => "observer",
            "birthday-audio" => "birthday_audio",
            "quickshell" => "quickshell",
            "lilith" => "lilith",
            _ => continue,
        };
        out.insert(key.into(), sha.into());
    }
    out
}

pub fn number(id: &str) -> Option<usize> {
    id.strip_prefix('R')?.parse().ok()
}

pub fn load(n: &Path, run: &Path) -> Result<Vec<Variant>> {
    let mut stages = vec![];
    for entry in fs::read_dir(run.join("stages"))? {
        let p = entry?.path();
        if p.extension().is_none_or(|s| s != "json") || p.ends_with("interactions.json") {
            continue;
        }
        let mut s: Stage = serde_json::from_slice(&fs::read(&p)?)?;
        if s.schema != "night-stage-1"
            || s.id.is_empty()
            || !s.id.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'_')
            || !p.ends_with(format!("{}.json", s.id))
        {
            return Err(format!("ficha inválida {}", p.display()).into());
        }
        let dir = run.join(&s.id);
        if s.tree.as_os_str().is_empty() {
            s.tree = dir.clone()
        }
        if s.tree != dir {
            return Err(format!("árbol fuera de la variante {}", s.id).into());
        }
        stages.push(s);
    }
    if !stages.iter().any(|s| s.id == "R0") {
        let id = fs::read_to_string(run.join("R0.id"))?;
        stages.push(Stage {
            id: "R0".into(),
            state: "base".into(),
            tree: run.join("R0"),
            tree_sha256: id.split_whitespace().next().unwrap_or_default().into(),
            ..Default::default()
        });
    }
    stages.sort_by_key(|s| (number(&s.id).unwrap_or(usize::MAX), s.id.clone()));
    let mut pins = installed(run);
    for s in &stages {
        if s.id == "R0" {
            pins.extend(s.binaries.clone());
        }
    }
    Ok(stages
        .into_iter()
        .map(|s| Variant::load(s, n, run, &pins))
        .collect())
}
