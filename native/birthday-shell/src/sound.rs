//! Volume, by way of birthday-audio. It runs only while the panel is open.
use crate::host::{Host, Job};
use serde_json::Value;
use std::process::Command;

#[derive(Default, Clone)]
pub struct Device {
    pub name: String,
    pub said: String,
    pub level: u32,
    pub mute: bool,
}

#[derive(Default)]
pub struct Sound {
    pub outs: Vec<Device>,
    pub ins: Vec<Device>,
    pub out: Option<usize>,
    pub mic: Option<usize>,
    wants: Vec<String>,
}

impl Sound {
    pub fn listen(&mut self, host: &mut Host) {
        host.run(
            Job::Sound,
            Command::new("birthday-audio").arg(std::process::id().to_string()),
        );
    }

    pub fn ask(&mut self, request: &str) {
        self.wants.push(format!("{request}\n"));
    }

    pub fn send(&mut self, host: &mut Host) {
        for want in self.wants.drain(..) {
            host.tell(Job::Sound, &want);
        }
    }

    pub fn hear(&mut self, line: &str) {
        let Ok(v) = serde_json::from_str::<Value>(line) else {
            return;
        };
        let list = |key: &str| -> Vec<Device> {
            v[key]
                .as_array()
                .into_iter()
                .flatten()
                .map(|d| Device {
                    name: d["name"].as_str().unwrap_or_default().into(),
                    said: d["description"].as_str().unwrap_or_default().into(),
                    level: d["volume"].as_u64().unwrap_or(0) as u32,
                    mute: d["mute"] == true,
                })
                .filter(|d| !d.name.ends_with(".monitor"))
                .collect()
        };
        (self.outs, self.ins) = (list("sinks"), list("sources"));
        self.out = self.outs.iter().position(|d| v["sink"] == d.name.as_str());
        self.mic = self.ins.iter().position(|d| v["source"] == d.name.as_str());
    }
}
