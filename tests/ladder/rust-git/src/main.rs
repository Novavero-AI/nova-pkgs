//! Prints what crates from three git repositories, and one of them from
//! crates.io too, make of their input.

fn main() {
    match anstyle_ls::parse("34;03") {
        Some(style) => println!("style: {:?} {:?}", style.get_fg_color(), style.get_effects()),
        None => println!("style: none"),
    }
    let queue = crossbeam_queue::SegQueue::new();
    queue.push(7);
    println!("queue: {:?} {:?}", queue.pop(), queue.pop());
    println!("itoa from git: {}", itoa_git::Buffer::new().format(1100));
    println!("itoa from crates.io: {}", itoa::Buffer::new().format(100));
}
