mod registry;
mod replay;
mod report;

use registry::{Variant, number};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::{
    collections::{BTreeMap, BTreeSet},
    env, fs,
    path::{Path, PathBuf},
};

type Result<T> = std::result::Result<T, Box<dyn std::error::Error>>;

struct Config {
    n: PathBuf,
    run: PathBuf,
    agents: bool,
    secs: usize,
}

fn setting(name: &str, default: usize) -> Result<usize> {
    match env::var(name) {
        Ok(s) => s
            .parse()
            .map_err(|_| format!("{name} debe ser un entero no negativo").into()),
        Err(_) => Ok(default),
    }
}

impl Config {
    fn new() -> Result<Self> {
        let cwd = env::current_dir()?;
        let n = env::var_os("NIGHT")
            .filter(|s| !s.is_empty())
            .map(PathBuf::from)
            .or_else(|| {
                cwd.ancestors()
                    .find(|p| p.join("PLAN.md").is_file() && p.join("current").is_dir())
                    .map(Path::to_owned)
            })
            .ok_or("no se encontró current junto a PLAN.md, indica NIGHT")?
            .canonicalize()?;
        let run = n
            .join("current")
            .canonicalize()
            .map_err(|_| "falta NIGHT/current")?;
        let secs = setting("SECS", 15)?;
        if !(1..=600).contains(&secs) {
            return Err("SECS fuera de 1..600".into());
        }
        Ok(Self {
            n,
            run,
            secs,
            agents: env::var("ALLOW_AGENTS").as_deref() == Ok("1"),
        })
    }
    fn label(&self) -> &str {
        if self.agents {
            "con agentes"
        } else {
            "sin agentes"
        }
    }
}

struct Pair<'a> {
    a: &'a Variant,
    b: &'a Variant,
    scenarios: Vec<String>,
}

fn scenarios(v: &Variant) -> Vec<String> {
    if v.stage.scenarios.is_empty() {
        return ["idle", "motion", "window", "zoomed", "pan"]
            .map(String::from)
            .to_vec();
    }
    v.stage.scenarios.clone()
}

fn plan<'a>(vs: &'a [Variant], sets: &[[String; 4]]) -> Result<Vec<Pair<'a>>> {
    let chain: Vec<_> = vs
        .iter()
        .filter(|v| number(&v.stage.id).is_some())
        .collect();
    let mut pairs: Vec<Pair> = vec![];
    let mut add = |a: &'a Variant, b: &'a Variant, list: Vec<String>| -> Result<()> {
        if a.stage.id == b.stage.id {
            return Err("par repetido consigo mismo".into());
        }
        let i = pairs
            .iter()
            .position(|p| p.a.stage.id == a.stage.id && p.b.stage.id == b.stage.id)
            .unwrap_or(pairs.len());
        if i == pairs.len() {
            pairs.push(Pair {
                a,
                b,
                scenarios: vec![],
            })
        }
        for s in list {
            if !matches!(
                s.as_str(),
                "idle"
                    | "motion"
                    | "window"
                    | "zoomed"
                    | "pan"
                    | "covered"
                    | "titles"
                    | "typing"
                    | "game"
            ) {
                return Err(format!("escenario desconocido {s}").into());
            }
            if !pairs[i].scenarios.contains(&s) {
                pairs[i].scenarios.push(s)
            }
        }
        Ok(())
    };
    for p in chain.windows(2) {
        add(p[0], p[1], scenarios(p[1]))?
    }
    if chain.len() > 2 {
        add(
            chain[0],
            chain[chain.len() - 1],
            chain.iter().skip(1).flat_map(|v| scenarios(v)).collect(),
        )?
    }
    for [base, x, y, xy] in sets {
        let find = |id: &str| {
            vs.iter()
                .find(|v| v.stage.id == id)
                .ok_or_else(|| format!("falta variante {id}"))
        };
        for id in [x, y, xy] {
            add(find(base)?, find(id)?, scenarios(find(xy)?))?
        }
    }
    Ok(pairs)
}

fn main() -> Result<()> {
    let mut args = env::args().skip(1);
    let action = args.next().unwrap_or_else(|| "status".into());
    let json = args.next();
    if !matches!(action.as_str(), "status" | "replay" | "report")
        || json.as_deref().is_some_and(|s| s != "--json")
        || args.next().is_some()
    {
        return Err("uso: sentinel-night status|replay|report [--json]".into());
    }
    let cfg = Config::new()?;
    let replay = action == "replay";
    let _lock = if replay {
        replay::guard(cfg.agents)?;
        Some(replay::lock(&cfg.n)?)
    } else {
        None
    };
    let mut remaining = if replay {
        setting("LIMIT", usize::MAX)?
    } else {
        0
    };
    let vs = registry::load(&cfg.n, &cfg.run)?;
    let path = cfg.run.join("stages/interactions.json");
    let sets: Vec<[String; 4]> = if path.try_exists()? {
        serde_json::from_slice(&fs::read(path)?)?
    } else {
        vec![]
    };
    let mut unregistered = vec![];
    for e in fs::read_dir(&cfg.run)? {
        let e = e?;
        let id = e.file_name().to_string_lossy().into_owned();
        if number(&id).is_some() && e.path().is_dir() && !vs.iter().any(|v| v.stage.id == id) {
            unregistered.push(id)
        }
    }
    unregistered.sort_by_key(|id| number(id));
    let mut unassigned = BTreeMap::new();
    let bench = cfg.run.join("evidence/bench");
    if bench.try_exists()? {
        for e in fs::read_dir(bench)? {
            let e = e?;
            let id = e.file_name().to_string_lossy().into_owned();
            if !id.starts_with("night-") && e.file_type()?.is_dir() {
                unassigned.insert(id, fs::read_dir(e.path())?.count());
            }
        }
    }
    let count = vs.iter().filter(|v| number(&v.stage.id).is_some()).count();
    let ordered = vs[..count].iter().enumerate().all(|(i, v)| {
        number(&v.stage.id) == Some(i)
            && (i == 0 || v.stage.parent.as_ref() == Some(&vs[i - 1].stage.id))
    });
    let mut rows = vec![];
    let mut chain = vec![];
    let mut failures = false;
    for (i, pair) in plan(&vs, &sets)?.iter().enumerate() {
        let name = format!("{}→{}", pair.a.stage.id, pair.b.stage.id);
        if i + 1 < count {
            chain.push(name.clone())
        }
        for s in &pair.scenarios {
            let samples = replay::windows(&cfg, pair, s, &mut remaining)?;
            let missing = samples.iter().flatten().filter(|w| !w.valid()).count();
            failures |= samples
                .iter()
                .flatten()
                .any(|w| !w.valid() && w.state != "pendiente");
            let metrics = report::metrics(&samples);
            rows.push(json!({"pair":name,"scenario":s,"missing":missing,"samples":samples,"metrics":metrics,
                "state":if missing>0 {"sin veredicto"}else{"completa"}}));
        }
    }
    let summary = report::summary(&rows, &chain, &sets, ordered);
    let mut physical = vec![];
    for v in &vs {
        for step in &v.stage.pending {
            if [
                "físic",
                "escritorio real",
                "sesión real",
                "pantalla real",
                "victus",
                "login",
                "hardware",
                "144 hz",
                "scanout",
                "gpu",
                "captura fría",
            ]
            .iter()
            .any(|word| step.to_lowercase().contains(word))
            {
                physical.push(format!("{} · {step}", v.stage.id));
            }
        }
    }
    let data = json!({"action":action,"agents":cfg.label(),"seconds":cfg.secs,"variants":vs,
        "unregistered":unregistered,"unassigned":unassigned,"pairs":rows,"summary":summary,"physical":physical});
    if json.is_some() {
        println!("{}", serde_json::to_string_pretty(&data)?)
    } else {
        report::print(&data)
    }
    if replay && failures {
        return Err("quedan ventanas inválidas".into());
    }
    Ok(())
}
