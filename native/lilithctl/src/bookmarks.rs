//! lilithctl owns the file. Readers can see either complete generation during a save.
use serde_json::{Value, json};
use std::collections::BTreeMap;
use std::env;
use std::fs::{self, File, OpenOptions};
use std::io::{self, Write};
use std::os::fd::AsRawFd;
use std::os::unix::fs::{DirBuilderExt, OpenOptionsExt, PermissionsExt};
use std::path::{Path, PathBuf};
use std::process::ExitCode;
use std::time::{SystemTime, UNIX_EPOCH};

type Marks = BTreeMap<u8, Value>;
const FILE: &str = "bookmarks.json";

pub fn directory() -> Result<PathBuf, String> {
    env::var_os("XDG_STATE_HOME")
        .filter(|s| !s.is_empty())
        .map(PathBuf::from)
        .or_else(|| {
            env::var_os("HOME")
                .filter(|s| !s.is_empty())
                .map(|s| PathBuf::from(s).join(".local/state"))
        })
        .map(|p| p.join("lilith"))
        .ok_or_else(|| "no XDG_STATE_HOME or HOME".into())
}

fn camera(v: &Value) -> Option<Value> {
    let x = v["x"].as_f64()?;
    let y = v["y"].as_f64()?;
    let zoom = v["zoom"].as_f64()?;
    let output = v["output"].as_str()?;
    let width = v["width"].as_u64()?;
    let height = v["height"].as_u64()?;
    if !x.is_finite()
        || !y.is_finite()
        || !zoom.is_finite()
        || zoom <= 0.0
        || output.is_empty()
        || output.contains(['\r', '\n', '\0'])
        || width == 0
        || height == 0
    {
        return None;
    }
    Some(json!({"x":x,"y":y,"zoom":zoom,"output":output,"width":width,"height":height}))
}

fn parse(data: &[u8]) -> Option<Marks> {
    let doc: Value = serde_json::from_slice(data).ok()?;
    if doc["version"].as_u64()? != 1 {
        return None;
    }
    let mut marks = Marks::new();
    for v in doc["marks"].as_array()? {
        if let (Some(slot @ 1..=9), Some(name), Some(saved), Some(mut mark)) = (
            v["slot"].as_u64(),
            v["name"].as_str(),
            v["saved"].as_str(),
            camera(v),
        ) {
            mark["slot"] = slot.into();
            mark["name"] = name.into();
            mark["saved"] = saved.into();
            marks.insert(slot as u8, mark);
        }
    }
    Some(marks)
}

fn encode(marks: &Marks) -> String {
    let entries = Value::Array(marks.values().cloned().collect());
    format!(r#"{{"version":1,"marks":{entries}}}"#)
}

fn read(dir: &Path) -> io::Result<(Marks, bool)> {
    match fs::read(dir.join(FILE)) {
        Ok(data) => match parse(&data) {
            Some(marks) => Ok((marks, false)),
            None => {
                eprintln!("lilithctl: invalid or unsupported {FILE}, ignoring it");
                Ok((Marks::new(), true))
            }
        },
        Err(e) if e.kind() == io::ErrorKind::NotFound => Ok((Marks::new(), false)),
        Err(e) => Err(e),
    }
}

// Lock the directory across read-modify-rename. A lock on the file itself
// would remain attached to the old inode after the first writer replaced it.
fn lock(dir: &Path) -> io::Result<File> {
    fs::DirBuilder::new()
        .recursive(true)
        .mode(0o700)
        .create(dir)?;
    let directory = File::open(dir)?;
    directory.set_permissions(fs::Permissions::from_mode(0o700))?;
    // File::lock requires newer Rust than the workspace's 1.85.
    unsafe extern "C" {
        fn flock(fd: i32, operation: i32) -> i32;
    }
    const LOCK_EX: i32 = 2;
    // SAFETY: the fd is open and remains owned by directory until drop.
    if unsafe { flock(directory.as_raw_fd(), LOCK_EX) } != 0 {
        return Err(io::Error::last_os_error());
    }
    Ok(directory)
}

fn write(dir: &Path, marks: &Marks, corrupt: bool) -> io::Result<()> {
    let path = dir.join(FILE);
    let tmp = dir.join(format!(".{FILE}.{}.tmp", std::process::id()));
    let mut file = OpenOptions::new()
        .write(true)
        .create_new(true)
        .mode(0o600)
        .open(&tmp)?;
    let result = (|| {
        writeln!(file, "{}", encode(marks))?;
        file.sync_all()?;
        if corrupt {
            fs::rename(&path, dir.join("bookmarks.json.bad"))?;
        }
        fs::rename(&tmp, path)
    })();
    if result.is_err() {
        let _ = fs::remove_file(tmp);
    }
    result
}

fn utc(seconds: u64) -> String {
    let mut days = seconds / 86400;
    let mut year = 1970;
    let leap = |year| year % 4 == 0 && (year % 100 != 0 || year % 400 == 0);
    loop {
        let n = if leap(year) { 366 } else { 365 };
        if days < n {
            break;
        }
        days -= n;
        year += 1;
    }
    let feb = if leap(year) { 29 } else { 28 };
    let mut month = 1;
    for n in [31, feb, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31] {
        if days < n {
            break;
        }
        days -= n;
        month += 1;
    }
    format!(
        "{year:04}-{month:02}-{:02}T{:02}:{:02}:{:02}Z",
        days + 1,
        seconds / 3600 % 24,
        seconds / 60 % 60,
        seconds % 60
    )
}

pub fn run(
    args: &[String],
    dir: &Path,
    ask: impl Fn(&str) -> Result<String, String>,
) -> Result<ExitCode, String> {
    let error = |e: io::Error| format!("{}: {e}", dir.join(FILE).display());
    let args: Vec<_> = args.iter().map(String::as_str).collect();
    if args == ["list"] {
        println!("{}", encode(&read(dir).map_err(error)?.0));
        return Ok(ExitCode::SUCCESS);
    }
    let (op, n, name) = match args.as_slice() {
        [op @ ("save" | "delete" | "go" | "peek"), n] => (*op, *n, None),
        [op @ ("save" | "rename"), n, name] => (*op, *n, Some(*name)),
        _ => return Err(super::USAGE.into()),
    };
    let Some(slot @ 1..=9) = n.parse::<u8>().ok() else {
        eprintln!("lilithctl: bookmark slot must be 1..9");
        return Ok(ExitCode::from(2));
    };
    let empty = || {
        eprintln!("lilithctl: bookmark {slot} is empty");
        Ok(ExitCode::from(3))
    };
    if op == "go" || op == "peek" {
        let (marks, _) = read(dir).map_err(error)?;
        let Some(mark) = marks.get(&slot) else {
            return empty();
        };
        let verb = if op == "peek" {
            "visit-held"
        } else {
            "camera-goto"
        };
        let goto = format!("{verb} {} {} {}", mark["x"], mark["y"], mark["zoom"]);
        let output = mark["output"].as_str().ok_or("invalid bookmark output")?;
        let mut reply = ask(&format!("{goto} {output}"))?;
        if reply == "err no output" {
            reply = ask(&goto)?;
        }
        return Ok(super::reply_status(&reply));
    }
    let directory = lock(dir).map_err(error)?;
    let (mut marks, corrupt) = read(dir).map_err(error)?;
    if op == "save" {
        let reply = ask("camera")?;
        if reply.starts_with("err") {
            return Ok(super::reply_status(&reply));
        }
        let mut mark = serde_json::from_str(&reply)
            .ok()
            .as_ref()
            .and_then(camera)
            .ok_or("invalid camera reply")?;
        let previous = marks.get(&slot).and_then(|v| v["name"].as_str());
        mark["name"] = name.or(previous).unwrap_or_default().into();
        mark["slot"] = slot.into();
        let now = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .map_err(|e| e.to_string())?;
        mark["saved"] = utc(now.as_secs()).into();
        marks.insert(slot, mark);
    } else if let Some(mark) = marks.get_mut(&slot) {
        if let Some(name) = name {
            mark["name"] = name.into();
        } else {
            marks.remove(&slot);
        }
    } else {
        return empty();
    }
    write(dir, &marks, corrupt).map_err(error)?;
    directory.sync_all().map_err(error)?;
    // The file is authoritative even when the compositor is unavailable.
    let _ = ask(&format!("bookmarks-changed {op} {slot}"));
    Ok(ExitCode::SUCCESS)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::MetadataExt;
    use std::sync::atomic::{AtomicUsize, Ordering};

    const CAMERA: &str =
        r#"{"x":12.125,"y":-30.875,"zoom":0.625,"output":"DP-1","width":1920,"height":1080}"#;

    struct TestDir(PathBuf);
    impl TestDir {
        fn new() -> Self {
            static ID: AtomicUsize = AtomicUsize::new(0);
            let path = env::temp_dir().join(format!(
                "lilith-marks-{}-{}",
                std::process::id(),
                ID.fetch_add(1, Ordering::Relaxed)
            ));
            fs::create_dir(&path).unwrap();
            Self(path)
        }

        fn call(&self, args: &[&str]) -> ExitCode {
            run(
                &args.iter().map(|a| a.to_string()).collect::<Vec<_>>(),
                &self.0,
                |request| {
                    if request == "camera" {
                        return Ok(CAMERA.into());
                    }
                    assert_eq!(
                        request,
                        format!("bookmarks-changed {} {}", args[0], args[1])
                    );
                    Ok("ok".into())
                },
            )
            .unwrap()
        }
    }
    impl Drop for TestDir {
        fn drop(&mut self) {
            fs::remove_dir_all(&self.0).unwrap()
        }
    }

    #[test]
    fn invalid_entries_dropped_and_last_valid_per_slot_wins() {
        let mut v: Value = serde_json::from_str(CAMERA).unwrap();
        v["name"] = "original".into();
        v["saved"] = utc(0).into();
        let mut entries = Vec::new();
        for slot in [9, 0, 10, 1, 9] {
            v["slot"] = slot.into();
            entries.push(v.clone());
            v["name"] = "last".into();
        }
        v["slot"] = 4.into();
        v["zoom"] = 0.into();
        entries.push(v.clone());
        v["zoom"] = (-1).into();
        entries.push(v.clone());
        v["zoom"] = 1.into();
        v["x"] = serde_json::from_str("1e999").unwrap();
        entries.push(v);
        let doc = json!({"version":1,"marks":entries});
        let marks = parse(doc.to_string().as_bytes()).unwrap();
        assert_eq!(marks.keys().copied().collect::<Vec<_>>(), [1, 9]);
        assert_eq!(marks[&9]["name"], "last");
        assert_eq!(parse(encode(&marks).as_bytes()).unwrap(), marks);
    }

    #[test]
    fn corrupt_and_unknown_version_recovered_only_on_save() {
        for bad in [
            "{",
            r#"{"version":2,"marks":[]}"#,
            r#"{"version":1,"marks":{}}"#,
        ] {
            let d = TestDir::new();
            let path = d.0.join(FILE);
            fs::write(&path, bad).unwrap();
            let (marks, corrupt) = read(&d.0).unwrap();
            assert!(corrupt);
            assert_eq!(encode(&marks), r#"{"version":1,"marks":[]}"#);
            assert_eq!(fs::read_to_string(&path).unwrap(), bad);
            assert_eq!(d.call(&["save", "1"]), ExitCode::SUCCESS);
            assert_eq!(
                fs::read_to_string(d.0.join("bookmarks.json.bad")).unwrap(),
                bad
            );
            assert_eq!(read(&d.0).unwrap().0[&1]["name"], "");
        }
    }

    #[test]
    fn atomic_private_replace_and_name_preservation() {
        let d = TestDir::new();
        let path = d.0.join(FILE);
        let name = "work \"A\" \n空";
        assert_eq!(d.call(&["save", "2", name]), ExitCode::SUCCESS);
        assert_eq!(fs::metadata(&d.0).unwrap().mode() & 0o777, 0o700);
        let old = File::open(&path).unwrap();
        assert_eq!(d.call(&["save", "2"]), ExitCode::SUCCESS);
        let new = fs::metadata(&path).unwrap();
        assert_eq!(new.mode() & 0o777, 0o600);
        assert_ne!(new.ino(), old.metadata().unwrap().ino());
        assert_eq!(read(&d.0).unwrap().0[&2]["name"], name);
        assert_eq!(d.call(&["rename", "2", "renamed"]), ExitCode::SUCCESS);
        assert_eq!(read(&d.0).unwrap().0[&2]["name"], "renamed");
        assert_eq!(fs::read_dir(&d.0).unwrap().count(), 1);
        assert_eq!(d.call(&["delete", "2"]), ExitCode::SUCCESS);
        assert!(read(&d.0).unwrap().0.is_empty());
    }

    #[test]
    fn slot_errors_never_contact_compositor() {
        let d = TestDir::new();
        for n in ["0", "10", "-1", "a", "1.5"] {
            for op in ["save", "go", "delete", "rename"] {
                let mut args = vec![op.to_string(), n.to_string()];
                if op == "rename" {
                    args.push("x".into());
                }
                assert_eq!(run(&args, &d.0, |_| panic!()).unwrap(), ExitCode::from(2));
            }
        }
        assert_eq!(
            run(&["go".into(), "9".into()], &d.0, |_| panic!()).unwrap(),
            ExitCode::from(3)
        );
    }

    #[test]
    fn go_retries_focused_output_only_when_saved_output_is_absent() {
        let d = TestDir::new();
        assert_eq!(d.call(&["save", "3"]), ExitCode::SUCCESS);
        for missing in [false, true] {
            let calls = std::cell::RefCell::new(Vec::new());
            let status = run(&["go".into(), "3".into()], &d.0, |line| {
                calls.borrow_mut().push(line.to_string());
                Ok(if missing && line.ends_with(" DP-1") {
                    "err no output"
                } else {
                    "ok"
                }
                .into())
            })
            .unwrap();
            assert_eq!(status, ExitCode::SUCCESS);
            let mut expected = vec!["camera-goto 12.125 -30.875 0.625 DP-1"];
            if missing {
                expected.push("camera-goto 12.125 -30.875 0.625");
            }
            assert_eq!(*calls.borrow(), expected);
        }
    }

    #[test]
    fn peek_asks_for_a_visit_that_ends_with_the_key() {
        let d = TestDir::new();
        assert_eq!(d.call(&["save", "3"]), ExitCode::SUCCESS);
        let _ = run(&["peek".into(), "3".into()], &d.0, |line| {
            assert_eq!(line, "visit-held 12.125 -30.875 0.625 DP-1");
            Ok("ok".into())
        })
        .unwrap();
    }

    #[test]
    fn writes_notify_once_after_replacement_even_if_notification_fails() {
        let d = TestDir::new();
        for args in [
            vec!["save", "3"],
            vec!["rename", "3", "Desk"],
            vec!["delete", "3"],
        ] {
            let count = std::cell::Cell::new(0);
            let command: Vec<_> = args.iter().map(|s| s.to_string()).collect();
            let status = run(&command, &d.0, |line| {
                if line == "camera" {
                    return Ok(CAMERA.into());
                }
                assert_eq!(line, format!("bookmarks-changed {} 3", args[0]));
                count.set(count.get() + 1);
                let (marks, corrupt) = read(&d.0).unwrap();
                assert!(!corrupt);
                match args[0] {
                    "save" => assert_eq!(marks[&3]["name"], ""),
                    "rename" => assert_eq!(marks[&3]["name"], "Desk"),
                    "delete" => assert!(marks.is_empty()),
                    _ => unreachable!(),
                }
                Err("socket unavailable".into())
            })
            .unwrap();
            assert_eq!(status, ExitCode::SUCCESS);
            assert_eq!(count.get(), 1);
        }
    }

    #[test]
    fn failed_write_and_read_only_commands_do_not_notify() {
        let d = TestDir::new();
        fs::write(d.0.join(format!(".{FILE}.{}.tmp", std::process::id())), "").unwrap();
        assert!(
            run(&["save".into(), "3".into()], &d.0, |request| {
                assert_eq!(request, "camera");
                Ok(CAMERA.into())
            })
            .is_err()
        );
        assert_eq!(
            run(&["list".into()], &d.0, |_| panic!()).unwrap(),
            ExitCode::SUCCESS
        );
        assert_eq!(
            run(&["delete".into(), "3".into()], &d.0, |_| panic!()).unwrap(),
            ExitCode::from(3)
        );
    }

    #[test]
    fn timestamps_in_utc() {
        assert_eq!(utc(0), "1970-01-01T00:00:00Z");
        assert_eq!(utc(951_827_696), "2000-02-29T12:34:56Z");
    }
}
