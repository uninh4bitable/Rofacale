//! lilithctl: talk to the Lilith control socket.
//!
//!   lilithctl <request> [args...]   send one request, print the reply
//!   lilithctl subscribe             print a JSON state line now and after every change
//!
//! Requests are documented in compositor/lilith/patches (src/ipc.h) and docs/LILITH.md.
//! Exit status: 0 ok or JSON reply, 1 "err" reply, 2 usage, 3 compositor not reachable.

use std::env;
use std::ffi::OsString;
use std::fs;
use std::io::{self, BufRead, BufReader, Write};
use std::os::unix::net::UnixStream;
use std::path::PathBuf;
use std::process::ExitCode;

const USAGE: &str = "usage: lilithctl [--socket PATH] <request> [args...]
requests: subscribe | state | activewindow | view N | toggleview N | tag N | toggletag N
          focus APP_ID | focus-title TITLE | place X Y W H (geometry of the next new window)
          close | fullscreen | center | home | zoomfit | zoomreset | zoom DELTA
          bar show|hide|toggle | dpms on|off|toggle | animations on|off|toggle | spawn CMD
          reload-colors | wallpaper PATH|none | debug (window internals, for bug reports) | quit";

/// Socket path: $LILITH_SOCKET, else the one for $WAYLAND_DISPLAY, else the only
/// lilith.*.sock in $XDG_RUNTIME_DIR (scripts started outside the session's environment).
fn socket_path() -> Option<PathBuf> {
    if let Some(p) = env::var_os("LILITH_SOCKET").filter(|p| !p.is_empty()) {
        return Some(PathBuf::from(p));
    }
    let runtime = PathBuf::from(env::var_os("XDG_RUNTIME_DIR")?);
    if let Some(display) = env::var_os("WAYLAND_DISPLAY").filter(|d| !d.is_empty()) {
        let mut name = OsString::from("lilith.");
        name.push(display);
        name.push(".sock");
        let p = runtime.join(name);
        if p.exists() {
            return Some(p);
        }
    }
    let mut found = fs::read_dir(&runtime)
        .ok()?
        .filter_map(|e| e.ok())
        .map(|e| e.path())
        .filter(|p| {
            p.file_name()
                .and_then(|n| n.to_str())
                .is_some_and(|n| n.starts_with("lilith.") && n.ends_with(".sock"))
        });
    let first = found.next()?;
    found.next().is_none().then_some(first)
}

fn run(args: Vec<String>) -> Result<ExitCode, String> {
    let mut args = args.into_iter().peekable();
    let mut socket = None;
    if args.peek().is_some_and(|a| a == "--socket") {
        args.next();
        socket = Some(PathBuf::from(args.next().ok_or(USAGE)?));
    }
    let request: Vec<String> = args.collect();
    if request.is_empty() || request[0] == "-h" || request[0] == "--help" {
        println!("{USAGE}");
        return Ok(ExitCode::from(if request.is_empty() { 2 } else { 0 }));
    }
    let line = request.join(" ");
    if line.contains('\n') {
        return Err("a request is one line".into());
    }
    let path = socket
        .or_else(socket_path)
        .ok_or("lilith is not running (no control socket found)")?;
    let mut stream = UnixStream::connect(&path).map_err(|e| format!("{}: {e}", path.display()))?;
    stream
        .write_all(format!("{line}\n").as_bytes())
        .map_err(|e| e.to_string())?;

    let mut reader = BufReader::new(stream);
    let stdout = io::stdout();
    let mut out = stdout.lock();
    let mut reply = String::new();
    if request[0] == "subscribe" {
        loop {
            reply.clear();
            match reader.read_line(&mut reply) {
                Ok(0) => return Ok(ExitCode::SUCCESS),
                Ok(_) => {
                    // A closed pipe (`lilithctl subscribe | head`) ends the stream quietly.
                    if out
                        .write_all(reply.as_bytes())
                        .and_then(|_| out.flush())
                        .is_err()
                    {
                        return Ok(ExitCode::SUCCESS);
                    }
                }
                Err(e) => return Err(e.to_string()),
            }
        }
    }
    if request[0] == "debug" {
        // A multi-line text dump, closed by a line "end".
        loop {
            reply.clear();
            if reader.read_line(&mut reply).map_err(|e| e.to_string())? == 0 {
                return Err("no reply (compositor closed the connection)".into());
            }
            if reply.trim_end() == "end" {
                return Ok(ExitCode::SUCCESS);
            }
            if let Some(why) = reply.strip_prefix("err") {
                eprintln!("lilithctl: {}", why.trim());
                return Ok(ExitCode::from(1));
            }
            out.write_all(reply.as_bytes()).map_err(|e| e.to_string())?;
        }
    }
    reader.read_line(&mut reply).map_err(|e| e.to_string())?;
    let reply = reply.trim_end();
    if reply.is_empty() {
        return Err("no reply (compositor closed the connection)".into());
    }
    if let Some(why) = reply.strip_prefix("err") {
        eprintln!("lilithctl: {}", why.trim_start());
        return Ok(ExitCode::from(1));
    }
    if reply != "ok" {
        let _ = writeln!(out, "{reply}");
    }
    Ok(ExitCode::SUCCESS)
}

fn main() -> ExitCode {
    match run(env::args().skip(1).collect()) {
        Ok(code) => code,
        Err(e) => {
            eprintln!("lilithctl: {e}");
            ExitCode::from(3)
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::net::UnixListener;
    use std::thread;

    fn serve(reply: &'static str) -> (PathBuf, thread::JoinHandle<String>) {
        let dir = env::temp_dir().join(format!(
            "lilithctl-test-{}-{}",
            std::process::id(),
            reply.len()
        ));
        let _ = fs::create_dir_all(&dir);
        let path = dir.join("lilith.test.sock");
        let _ = fs::remove_file(&path);
        let listener = UnixListener::bind(&path).unwrap();
        let handle = thread::spawn(move || {
            let (stream, _) = listener.accept().unwrap();
            let mut reader = BufReader::new(stream);
            let mut line = String::new();
            reader.read_line(&mut line).unwrap();
            reader.get_mut().write_all(reply.as_bytes()).unwrap();
            line
        });
        (path, handle)
    }

    fn call(path: &std::path::Path, req: &[&str]) -> ExitCode {
        let mut v = vec!["--socket".to_string(), path.display().to_string()];
        v.extend(req.iter().map(|s| s.to_string()));
        run(v).unwrap()
    }

    #[test]
    fn joins_arguments_into_one_request_line() {
        let (path, server) = serve("ok\n");
        assert_eq!(
            call(&path, &["spawn", "foot", "-e", "true"]),
            ExitCode::SUCCESS
        );
        assert_eq!(server.join().unwrap(), "spawn foot -e true\n");
    }

    #[test]
    fn err_reply_is_exit_1() {
        let (path, server) = serve("err none\n");
        assert_eq!(call(&path, &["focus", "nothing"]), ExitCode::from(1));
        server.join().unwrap();
    }

    #[test]
    fn rejects_multiline_requests() {
        assert!(run(vec!["spawn".into(), "a\nquit".into()]).is_err());
    }
}
