fn main() {
    println!("cargo:rerun-if-changed=icons/icon.ico");
    println!("cargo:rerun-if-changed=icons/icon.png");
    println!(
        "cargo:rustc-env=BIFROST_TARGET={}",
        std::env::var("TARGET").unwrap()
    );
    tauri_build::build()
}
