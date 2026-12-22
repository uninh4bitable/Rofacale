use super::*;
use replay::Sample;

const UP: &str = "regresión";
const DOWN: &str = "mejora";
const SAME: &str = "sin diferencia detectable";
pub const NONE: &str = "sin veredicto";

fn median(v: &[f64]) -> f64 {
    let mut sorted = v.to_vec();
    sorted.sort_by(f64::total_cmp);
    let i = sorted.len() / 2;
    (sorted[i] + sorted[(sorted.len() - 1) / 2]) / 2.
}

fn stats(v: &[f64]) -> Value {
    if v.is_empty() {
        return json!({"n":0,"median":null,"mad":null});
    }
    let m = median(v);
    let mad = median(&v.iter().map(|x| (x - m).abs()).collect::<Vec<_>>());
    json!({"median":m,"mad":mad,"n":v.len()})
}

fn compare(samples: &[Vec<Sample>; 2], k: &str) -> Value {
    let [a, b] = samples.each_ref().map(|s| {
        s.iter()
            .filter_map(|w| w.metrics[k].as_f64())
            .collect::<Vec<_>>()
    });
    let mut row = json!({"a":stats(&a),"b":stats(&b),"verdict":NONE,"confidence":"insuficiente",
        "next":"completar tres pares válidos"});
    if a.len() != 3 || b.len() != 3 || samples.iter().flatten().any(|w| w.qs != samples[0][0].qs) {
        return row;
    }
    let delta = median(&b) - median(&a);
    let relative = if k.ends_with("_mib") { 0.02 } else { 0.05 };
    let limit = (relative * median(&a).abs())
        .max(3. * (row["a"]["mad"].as_f64().unwrap() + row["b"]["mad"].as_f64().unwrap()));
    let agree = a.iter().zip(&b).all(|(x, y)| (y - x) * delta > 0.);
    let signal = delta.abs() > limit && agree;
    row["delta"] = json!(delta);
    row["threshold"] = json!(limit);
    row["agree"] = json!(agree);
    row["verdict"] = json!(if !signal {
        SAME
    } else if delta > 0. {
        UP
    } else {
        DOWN
    });
    row["confidence"] = json!(if signal {
        "3/3, supera umbral"
    } else {
        "señal insuficiente"
    });
    row["next"] = json!(if signal {
        "repetir sin ese cambio en la etapa y al final si las dependencias lo permiten"
    } else {
        "ampliar la muestra si es crítico"
    });
    row
}

pub fn metrics(samples: &[Vec<Sample>; 2]) -> Value {
    let keys: BTreeSet<_> = samples
        .iter()
        .flatten()
        .filter_map(|s| s.metrics.as_object())
        .flat_map(|m| m.iter().filter(|(_, v)| v.is_number()).map(|(k, _)| k))
        .collect();
    let mut rows = json!({});
    for k in keys {
        rows[k] = compare(samples, k)
    }
    rows
}

pub fn summary(rows: &[Value], chain: &[String], sets: &[[String; 4]], ordered: bool) -> Value {
    let scenarios: BTreeSet<_> = rows
        .iter()
        .map(|r| r["scenario"].as_str().unwrap())
        .collect();
    let mut all = vec![];
    for scenario in scenarios {
        let pairs: BTreeMap<_, _> = rows
            .iter()
            .filter(|r| r["scenario"] == scenario)
            .map(|r| (r["pair"].as_str().unwrap(), &r["metrics"]))
            .collect();
        let keys: BTreeSet<_> = pairs
            .values()
            .flat_map(|m| m.as_object().unwrap().keys())
            .collect();
        for k in keys {
            let result = |p: &str| pairs.get(p).map(|m| &m[k]).unwrap_or(&Value::Null);
            let mut first = Value::Null;
            let mut complete = ordered;
            let mut signs = BTreeSet::new();
            for p in chain {
                let r = result(p);
                let Some(d) = r["delta"].as_f64() else {
                    complete = false;
                    continue;
                };
                if d != 0. {
                    signs.insert(d > 0.);
                }
                if first.is_null() && r["verdict"] != SAME {
                    first = json!({"pair":p,"delta":d,"verdict":r["verdict"],"confidence":r["confidence"],"next":r["next"],"confirmed":complete});
                }
            }
            let mut interactions = vec![];
            for [base, x, y, xy] in sets {
                let verdict = |id: &str| &result(&format!("{base}→{id}"))["verdict"];
                let state = if [x, y, xy]
                    .iter()
                    .any(|id| verdict(id).is_null() || verdict(id) == NONE)
                {
                    NONE
                } else if verdict(x) != UP && verdict(y) != UP && verdict(xy) == UP {
                    "interacción"
                } else {
                    "sin interacción detectable"
                };
                interactions.push(json!({"set":[base,x,y,xy],"verdict":state}));
            }
            let bisect = if !complete {
                "no, serie incompleta o desordenada"
            } else if signs.len() > 1 {
                "no, serie no monotónica"
            } else if first.is_null() {
                "no, sin salto reproducible"
            } else {
                "posible, verificar monotonicidad en físico"
            };
            all.push(json!({"scenario":scenario,"metric":k,"first":first,"bisect":bisect,"interactions":interactions}));
        }
    }
    json!(all)
}

fn fmt(v: &Value) -> String {
    match v.as_f64() {
        Some(x) => format!("{x:+.4}"),
        None => "—".into(),
    }
}

pub fn print(data: &Value) {
    println!(
        "Banco virtual · {} · {} s · sin certificación física",
        data["agents"].as_str().unwrap(),
        data["seconds"]
    );
    for v in data["variants"].as_array().unwrap() {
        let id = v["id"].as_str().unwrap();
        let errors = &v["errors"];
        let check = if errors == &json!([]) {
            "OK".to_string()
        } else {
            format!("identidad errónea {errors}")
        };
        let label = match v["parent"].as_str() {
            Some(parent) => format!("{id} ← {parent} · {}", v["plan"].as_str().unwrap()),
            None => id.into(),
        };
        println!("{label} · {} · {check}", v["state"].as_str().unwrap());
        if data["action"] == "status" {
            for k in ["tree", "lilith", "wlroots"] {
                let now = &v["now"][k];
                let expected = if k == "tree" {
                    &v["tree_sha256"]
                } else {
                    &v["binaries"][k]
                };
                print!("  {k} {}", now.as_str().unwrap());
                if now != expected {
                    print!(" · registro {expected}")
                }
                println!();
            }
            for p in v["pending"].as_array().unwrap() {
                println!("  Pendiente · {}", p.as_str().unwrap())
            }
        }
    }
    for id in data["unregistered"].as_array().unwrap() {
        println!("{} sin ficha, excluida", id.as_str().unwrap())
    }
    for (name, n) in data["unassigned"].as_object().unwrap() {
        println!("evidence/bench/{name} · {n} ventanas sin asignar, excluidas")
    }
    let mut pending = Vec::<(&str, Vec<String>)>::new();
    for r in data["pairs"].as_array().unwrap() {
        let pair = r["pair"].as_str().unwrap();
        let s = r["scenario"].as_str().unwrap();
        if r["missing"] != 0 {
            if pending.last().is_none_or(|(p, _)| *p != pair) {
                pending.push((pair, vec![]))
            }
            pending
                .last_mut()
                .unwrap()
                .1
                .push(format!("{s} {}/6", r["missing"]));
        }
        if data["action"] != "report" {
            continue;
        }
        let paths = r["samples"]
            .as_array()
            .unwrap()
            .iter()
            .flat_map(|side| side.as_array().unwrap())
            .filter(|w| {
                w["path"]
                    .as_str()
                    .is_some_and(|p| p.ends_with(".ok") || p.ends_with(".failed"))
            })
            .map(|w| {
                format!(
                    "{} {}",
                    w["state"].as_str().unwrap(),
                    w["path"].as_str().unwrap()
                )
            })
            .collect::<Vec<_>>();
        if !paths.is_empty() {
            println!("{pair} {s} · {}", paths.join(" · "))
        }
        for (k, m) in r["metrics"].as_object().unwrap() {
            let stat = |v: &Value| format!("{}±{} n={}", fmt(&v["median"]), fmt(&v["mad"]), v["n"]);
            println!(
                "{pair} {s} {k} {} → {} Δ{} · {} · {} · {}",
                stat(&m["a"]),
                stat(&m["b"]),
                fmt(&m["delta"]),
                m["verdict"].as_str().unwrap(),
                m["confidence"].as_str().unwrap(),
                m["next"].as_str().unwrap()
            );
        }
    }
    for (pair, list) in pending {
        println!("{pair} faltan {} · {NONE}", list.join(", "))
    }
    if data["action"] == "report" {
        if data["summary"] == json!([]) {
            println!(
                "{NONE} · sin muestras verificadas. Bisección no disponible. Siguiente prueba, completar replay."
            )
        }
        for m in data["summary"].as_array().unwrap() {
            let f = &m["first"];
            let first = if f.is_null() {
                "sin salto confirmado".into()
            } else {
                format!(
                    "{} {} {} Δ{}",
                    if f["confirmed"] == true {
                        "PRIMER salto"
                    } else {
                        "salto observado, faltan vecinos"
                    },
                    f["pair"].as_str().unwrap(),
                    f["verdict"].as_str().unwrap(),
                    fmt(&f["delta"])
                )
            };
            println!(
                "{} {} · {first} · bisección {}",
                m["scenario"].as_str().unwrap(),
                m["metric"].as_str().unwrap(),
                m["bisect"].as_str().unwrap()
            );
            for item in m["interactions"].as_array().unwrap() {
                println!("  {} · {}", item["set"], item["verdict"].as_str().unwrap())
            }
        }
    }
    println!("Cola física pendiente (pasos del registro)");
    for item in data["physical"].as_array().unwrap() {
        println!("  {}", item.as_str().unwrap())
    }
}
