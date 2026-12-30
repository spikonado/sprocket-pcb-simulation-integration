//! `pcb-sim`, which runs the engines unpacked next to it and reports a verdict.

use std::path::PathBuf;
use std::process::{Command as Process, ExitCode};

use anyhow::Context;
use clap::Parser;

mod check;
mod circuit;
mod plot;
mod raw;

#[derive(Debug, Parser)]
#[command(about = "Simulate circuits and boards before you build them")]
enum Command {
    /// Simulate a KiCad schematic or a SPICE netlist with ngspice
    Circuit(circuit::Args),
}

/// Prints the summary as JSON, and fails unless every check passed.
fn main() -> anyhow::Result<ExitCode> {
    let engines = Engines::next_to_executable()?;
    let summary = match Command::parse() {
        Command::Circuit(args) => circuit::run(&args, &engines)?,
    };
    println!("{}", serde_json::to_string_pretty(&summary)?);
    Ok(if summary.passed() {
        ExitCode::SUCCESS
    } else {
        ExitCode::FAILURE
    })
}

struct Engines {
    root: PathBuf,
}

impl Engines {
    fn next_to_executable() -> anyhow::Result<Self> {
        let executable = std::env::current_exe().context("Couldn't find pcb-sim's own path")?;
        let root = executable.parent().context("pcb-sim has no directory")?;
        Ok(Self {
            root: root.to_owned(),
        })
    }

    fn ngspice(&self) -> Process {
        let ngspice = self.root.join("ngspice");
        let mut process = Process::new(ngspice.join("bin").join("ngspice"));
        process.env("SPICE_LIB_DIR", ngspice.join("share").join("ngspice"));
        process
    }
}
