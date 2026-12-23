use std::process::Command;

// Runs the program, which loads zlib's DLL before the fixup has written the
// DLL's store path into it.
#[test]
fn the_program_runs_with_the_tests_feature() {
    let output = Command::new(env!("CARGO_BIN_EXE_inputs-checks"))
        .output()
        .expect("the program did not start");
    assert!(output.status.success());
    let printed = String::from_utf8_lossy(&output.stdout);
    assert!(printed.contains("the tests' feature: on"), "{printed}");
}

#[test]
fn the_test_library_loads_the_dll() {
    assert_eq!(inputs_checks::library_version(), inputs_checks::header_version());
}

#[test]
fn passes_unless_asked_to_fail() {
    assert!(
        !cfg!(feature = "failing-test"),
        "the failing-test feature fails this test"
    );
}
