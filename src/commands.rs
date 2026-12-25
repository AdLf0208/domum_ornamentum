//! `/domum_ornamentum info`: read back the carried decorative stacks and their
//! material-data components through `horizon-ctl chat`, the fail-capable way to
//! prove the cutter's output components in game.

use mod_api::{Command, CommandInvocation, ServerHost, Text};

use crate::cutter;

/// Register this port's one command usage.
pub fn register(commands: &mut Vec<Command>) {
    commands.push(Command::new("domum_ornamentum info"));
}

/// Run one of this port's parsed commands; answers whether it was ours.
pub fn run(host: &mut dyn ServerHost, command: &CommandInvocation) -> bool {
    let words: Vec<&str> = command.literals.iter().map(String::as_str).collect();
    match words.as_slice() {
        ["domum_ornamentum", "info"] => info(host),
        _ => return false,
    }
    true
}

fn say(host: &mut dyn ServerHost, line: String) {
    let _ = host.commands().feedback(Text::literal(line));
}

fn info(host: &mut dyn ServerHost) {
    let Some(player) = host.players().acting_player() else {
        say(host, "domum_ornamentum info: no acting player".to_owned());
        return;
    };
    let Some(slots) = player.inventory_slots(host) else {
        say(
            host,
            "domum_ornamentum info: inventory unavailable".to_owned(),
        );
        return;
    };
    let mut found = 0;
    for (_, stack) in slots {
        if stack.item().id(host).starts_with("domum_ornamentum:") {
            found += 1;
            let line = format!("domum_ornamentum slot: {}", cutter::describe(host, &stack));
            say(host, line);
        }
    }
    if found == 0 {
        say(
            host,
            "domum_ornamentum info: no Domum Ornamentum stacks".to_owned(),
        );
    }
}
