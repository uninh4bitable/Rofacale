use super::*;
use crate::registry::hash;
use std::{
    os::fd::AsRawFd,
    process::{Command, exit},
};

pub fn guard(allow: bool) -> Result<Vec<String>> {
    let mut active = vec![];
    for e in fs::read_dir("/proc")? {
        let p = e?.path();
        if !p.join("comm").is_file() {
            continue;
        }
        let name = fs::read_to_string(p.join("comm")).unwrap_or_default();
        if matches!(name.trim(), "codex" | "claude")
            && !fs::read_to_string(p.join("status"))
                .unwrap_or_default()
                .contains("State:\tZ")
        {
            active.push(format!("{} {}", name.trim(), p.display()));
        }
    }
    if !allow && !active.is_empty() {
        eprintln!("Agentes activos {active:?}. Cierra los agentes o usa ALLOW_AGENTS=1.");
        exit(3)
    }
    Ok(active)
}

pub fn lock(n: &Path) -> Result<fs::File> {
    let f = fs::File::options()
        .create(true)
        .append(true)
        .open(n.join("replay.lock"))?;
    // The descriptor stays open until replay exits, including interruption by SIGINT.
    if unsafe { libc::flock(f.as_raw_fd(), libc::LOCK_EX | libc::LOCK_NB) } != 0 {
        return Err("no se pudo tomar replay.lock, comprueba si hay otro replay".into());
    }
    Ok(f)
}

#[derive(Serialize)]
pub struct Sample {
    pub path: PathBuf,
    pub state: String,
    #[serde(skip)]
    pub metrics: Value,
    #[serde(skip)]
    pub qs: Value,
}

const WRONG: &str = "identidad errónea";
const OK: &str = "ok";
impl Sample {
    fn invalid(path: &Path, state: &str) -> Self {
        Self {
            path: path.into(),
            state: state.into(),
            metrics: Value::Null,
            qs: Value::Null,
        }
    }
    pub fn valid(&self) -> bool {
        self.state == OK
    }
}

struct Slot<'a> {
    cfg: &'a Config,
    v: &'a Variant,
    scenario: &'a str,
    name: String,
    dir: PathBuf,
}

fn read(path: &Path) -> Value {
    fs::read(path)
        .ok()
        .and_then(|b| serde_json::from_slice(&b).ok())
        .unwrap_or_default()
}

impl Slot<'_> {
    fn attempts(&self) -> Result<BTreeSet<PathBuf>> {
        let mut paths = BTreeSet::new();
        if self.dir.try_exists()? {
            for e in fs::read_dir(&self.dir)? {
                let e = e?;
                let name = e.file_name();
                let parts: Vec<_> = name.to_str().unwrap_or_default().split('.').collect();
                if parts.len() == 3
                    && parts[0] == self.scenario
                    && parts[1].parse::<u128>().is_ok()
                    && matches!(parts[2], "ok" | "failed")
                    && e.file_type()?.is_dir()
                {
                    paths.insert(e.path());
                }
            }
        }
        Ok(paths)
    }

    fn check(&self, path: &Path) -> Sample {
        let file = path.join("result.json");
        let r = read(&file);
        let record = read(&path.join("identity.json"));
        let m = &record["night"];
        if m.is_null() {
            return Sample::invalid(path, "sin comprobación");
        }
        if m["slot"] != self.name
            || m["agents"] != self.cfg.label()
            || m["prefix"] != json!(self.v.prefix)
            || m["bin"] != json!(self.v.bin)
            || m["before"] != json!(self.v.now)
            || m["after"] != m["before"]
            || !self.v.errors.is_empty()
        {
            return Sample::invalid(path, WRONG);
        }
        if !path.extension().is_some_and(|e| e == "ok")
            || m["success"] != true
            || r["schema"] != "night-1"
            || r["scenario"] != self.scenario
            // Functions or settings switched on by hand: another load.
            || ["on", "set"].iter().any(|k| r[*k].as_str().is_some_and(|v| !v.is_empty()))
            || !r["seconds"]
                .as_f64()
                .is_some_and(|s| (s - self.cfg.secs as f64).abs() < 1.0)
            || !r["metrics"]
                .as_object()
                .is_some_and(|map| map.values().any(Value::is_number))
        {
            return Sample::invalid(path, "fallo del arnés");
        }
        if m["identity"] != OK
            || !self.v.matches(&r["identity"])
            || !self.v.matches(&record)
            || record["quickshell"] != r["identity"]["quickshell"]
            || m["result_sha256"] != hash(&file)
        {
            return Sample::invalid(path, WRONG);
        }
        Sample {
            path: path.into(),
            state: OK.into(),
            metrics: r["metrics"].clone(),
            qs: r["identity"]["quickshell"].clone(),
        }
    }

    fn execute(&self, old: &BTreeSet<PathBuf>) -> Result<Sample> {
        let c = self.cfg;
        let before = self.v.measure(&c.n, &c.run);
        if before != self.v.now || !self.v.errors.is_empty() {
            return Ok(Sample::invalid(&self.dir, WRONG));
        }
        let start = guard(c.agents)?;
        if c.n.join("current").canonicalize()? != c.run {
            return Err("cambió current".into());
        }
        let status = Command::new(c.n.join("sweep"))
            .env("OBS", c.run.join("R0"))
            .env_remove("NIGHT_EVENTS")
            .env_remove("NIGHT_ON")
            .env_remove("NIGHT_SET")
            .env_remove("BIRTHDAY_TEST_QS")
            .arg(&self.name)
            .arg(&self.v.shell)
            .arg(&self.v.prefix)
            .arg(&self.v.bin)
            .arg(c.secs.to_string())
            .arg("1")
            .arg(self.scenario)
            .stdout(std::process::Stdio::null())
            .status()?;
        let end = guard(true)?;
        let after = self.v.measure(&c.n, &c.run);
        let paths = self.attempts()?;
        let new: Vec<_> = paths.difference(old).collect();
        let [path] = new.as_slice() else {
            return Err(format!("sweep {status}, salida ambigua en {}", self.dir.display()).into());
        };
        let file = path.join("identity.json");
        let mut id = read(&file);
        if !id.is_object() {
            id = json!({})
        }
        let identity = if before == after && self.v.matches(&id) {
            OK
        } else {
            WRONG
        };
        id["night"] = json!({"identity":identity,"slot":self.name,"prefix":self.v.prefix,"bin":self.v.bin,
            "agents":c.label(),"start":start,"end":end,"before":before,"after":after,
            "success":status.success() && (c.agents || end.is_empty()),
            "result_sha256":hash(&path.join("result.json"))});
        let tmp = path.join("identity.json.new");
        fs::write(&tmp, serde_json::to_vec_pretty(&id)?)?;
        fs::rename(tmp, file)?;
        if !c.agents && !end.is_empty() {
            eprintln!("Agentes detectados durante sweep");
            exit(3)
        }
        Ok(self.check(path))
    }

    fn get(&self, remaining: &mut usize) -> Result<Sample> {
        let attempts = self.attempts()?;
        let mut selected = Sample::invalid(
            &self.dir,
            if self.v.errors.is_empty() {
                "pendiente"
            } else {
                WRONG
            },
        );
        for path in &attempts {
            let sample = self.check(path);
            if sample.valid() && selected.valid() {
                return Ok(Sample::invalid(&self.dir, "ambigua"));
            }
            if sample.valid() || !selected.valid() && selected.state != WRONG {
                selected = sample
            }
        }
        if *remaining > 0 && !selected.valid() && self.v.errors.is_empty() {
            *remaining -= 1;
            selected = self.execute(&attempts)?;
        }
        Ok(selected)
    }
}

pub fn windows(
    c: &Config,
    pair: &Pair,
    scenario: &str,
    remaining: &mut usize,
) -> Result<[Vec<Sample>; 2]> {
    let mut out = [vec![], vec![]];
    for (round, order) in [[0, 1], [1, 0], [0, 1]].into_iter().enumerate() {
        for side in order {
            let v = [pair.a, pair.b][side];
            let name = format!(
                "night-{}-{}-{}s-{}-{}-{}-{}",
                pair.a.stage.id,
                pair.b.stage.id,
                c.secs,
                if c.agents { "agents" } else { "clean" },
                scenario,
                round + 1,
                v.stage.id
            );
            let dir = c.run.join("evidence/bench").join(&name);
            let slot = Slot {
                cfg: c,
                v,
                scenario,
                name,
                dir,
            };
            out[side].push(slot.get(remaining)?);
        }
    }
    Ok(out)
}
