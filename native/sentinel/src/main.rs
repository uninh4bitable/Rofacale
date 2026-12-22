mod audit;
mod capture;
mod linux;
mod metrics;
mod pulse;
mod report;
mod stage;
use std::{env, process::ExitCode};
type Result<T> = std::result::Result<T, Box<dyn std::error::Error>>;
const HELP: &str = "mugen-sentinel
 stage01 DIR | stage02 DIR | stage03 DIR | stage04 DIR   wait for clean desktop, then 3 x 60 s and 20 min
                             (installed-A/B/C/D); stage03 and stage04 add 5 min of pulse on the shell
 audit QML_DIR
 bench FILE | baseline FILE   [--full] [--seconds 60] [--repeat N] [--interval-ms 5000] [--delay SEC]
   --profile development-idle|clean-idle|sandbox|diagnostic [--sandbox-root PID]
   --scenario warm-idle|cold-idle|panels|panzoom|fullscreen|theme|soak
   --revision BUILD --conditions SETUP (required for baseline)
 detail FILE                 Markdown with process and memory tables
 report FILE[,FILE...]        Markdown
 compare BEFORE AFTER [--relative-pct 5]   0 clear, 1 regression, 2 error, 3 inconclusive
 frames PLOCK_TRACE_LOG       JSON pacing and presentation latency
 pulse PID [--seconds 60] [--interval-ms 2]   JSON: children started, switches per thread, CPU
Passive capture only. See docs/SENTINEL.md for scenario drivers.";
fn run() -> Result<u8> {
    let args: Vec<_> = env::args().skip(1).collect();
    match args.as_slice() {
        [] => println!("{HELP}"),
        [s] if s == "--help" || s == "-h" => println!("{HELP}"),
        [s, file, rest @ ..] if s == "bench" || s == "baseline" => {
            let full = rest.first().is_some_and(|v| v == "--full");
            let options = if full { &rest[1..] } else { rest };
            report::show(&capture::capture(s == "baseline", file, options)?, full)
        }
        [s, file] if s == "report" => report::show(&report::pool(file)?, true),
        [s, a, b, rest @ ..] if s == "compare" => {
            let rel = match rest {
                [] => 5.,
                [flag, n] if flag == "--relative-pct" => n.parse::<f64>()?,
                _ => return Err(HELP.into()),
            };
            if !rel.is_finite() || rel < 0. {
                return Err("invalid threshold".into());
            }
            return Ok(report::compare(
                &report::pool(a)?,
                &report::pool(b)?,
                rel / 100.,
            ));
        }
        [s, path] if s == "detail" => stage::detail(path)?,
        [s, dir] if s == "stage01" => stage::run(dir, "installed-A")?,
        [s, dir] if s == "stage02" => stage::run(dir, "installed-B")?,
        [s, dir] if s == "stage03" => stage::run(dir, "installed-C")?,
        [s, dir] if s == "stage04" => stage::run(dir, "installed-D")?,
        [s, dir] if s == "audit" => audit::audit(dir)?,
        [s, rest @ ..] if s == "pulse" => pulse::run(rest)?,
        [s, file] if s == "frames" => println!(
            "{}",
            serde_json::to_string_pretty(&audit::frames(&std::fs::read_to_string(file)?)?)?
        ),
        _ => return Err(HELP.into()),
    }
    Ok(0)
}
fn main() -> ExitCode {
    match run() {
        Ok(code) => ExitCode::from(code),
        Err(e) => {
            eprintln!("sentinel: {e}");
            ExitCode::from(2)
        }
    }
}
