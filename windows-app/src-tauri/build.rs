fn main() {
    println!(
        "cargo:rustc-env=BIFROST_TARGET={}",
        std::env::var("TARGET").unwrap()
    );
    tauri_build::build()
}
