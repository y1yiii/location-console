#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]
use serde_json::{json, Value};
use std::{
    io::{BufRead, BufReader, Write},
    process::{Child, ChildStdin, Command, Stdio},
    sync::{
        atomic::{AtomicBool, Ordering},
        Arc, Mutex,
    },
};
use tauri::{Emitter, Manager};

struct Bridge {
    child: Child,
    input: ChildStdin,
    output: BufReader<std::process::ChildStdout>,
}
impl Bridge {
    fn start(app: &tauri::AppHandle) -> Result<Self, String> {
        let name = if cfg!(windows) {
            "bifrost-engine.exe"
        } else {
            "bifrost-engine"
        };
        let mut binary = std::env::current_exe()
            .map_err(|_| "无法定位设备后台")?
            .with_file_name(name);
        #[cfg(debug_assertions)]
        if !binary.exists() {
            binary = std::path::PathBuf::from(env!("CARGO_MANIFEST_DIR"))
                .join("binaries")
                .join(format!(
                    "bifrost-engine-{}{}",
                    env!("BIFROST_TARGET"),
                    if cfg!(windows) { ".exe" } else { "" }
                ));
        }
        let root = app
            .path()
            .config_dir()
            .map_err(|_| "无法读取本机数据目录")?
            .join("BifrostProbe");
        let mut cmd = Command::new(binary);
        cmd.args(["--desktop", "--backend", "coredevice", "--data-dir"])
            .arg(root)
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::null());
        #[cfg(windows)]
        {
            use std::os::windows::process::CommandExt;
            cmd.creation_flags(0x08000000);
        }
        for (key, _) in std::env::vars() {
            let upper = key.to_uppercase();
            if upper == "UDID"
                || upper == "USBMUXD_SOCKET_ADDRESS"
                || upper == "ENABLE_GO_IOS_AGENT"
                || upper.starts_with("GO_IOS_")
            {
                cmd.env_remove(key);
            }
        }
        let mut child = cmd
            .spawn()
            .map_err(|_| "设备后台无法启动，请确认已完整安装 Bifrost")?;
        let input = child.stdin.take().ok_or("后台输入不可用")?;
        let output = BufReader::new(child.stdout.take().ok_or("后台输出不可用")?);
        Ok(Self {
            child,
            input,
            output,
        })
    }
    fn call(&mut self, request: Value) -> Result<Value, String> {
        if self
            .child
            .try_wait()
            .map_err(|_| "设备后台状态不可用")?
            .is_some()
        {
            return Err(
                "设备后台已退出。请关闭旧验证工具并重新打开 Bifrost；未确认的会话会保留恢复记录。"
                    .into(),
            );
        }
        let mut bytes = serde_json::to_vec(&request).map_err(|_| "请求格式错误")?;
        if bytes.len() >= 23_900_000 {
            return Err("GPX 内容过大，请简化轨迹或移除多余元数据后重试。".into());
        }
        bytes.push(b'\n');
        self.input
            .write_all(&bytes)
            .map_err(|_| "设备后台已断开，恢复记录已保留")?;
        self.input.flush().map_err(|_| "后台发送失败")?;
        let mut line = String::new();
        self.output
            .read_line(&mut line)
            .map_err(|_| "后台响应中断")?;
        serde_json::from_str(&line)
            .map_err(|_| "后台无法响应。请先关闭旧验证工具再重新打开；恢复记录仍保留。".into())
    }
}
struct Backend {
    bridge: Arc<Mutex<Bridge>>,
    closing: AtomicBool,
}
const ACTIONS: &[&str] = &[
    "state",
    "scan",
    "select_device",
    "connect",
    "prepare",
    "select_route",
    "rename",
    "delete",
    "duration",
    "start",
    "point",
    "clear",
    "report",
    "dismiss_error",
];
#[tauri::command]
fn exit_unconfirmed(app: tauri::AppHandle) {
    app.exit(0)
}
#[tauri::command]
async fn dispatch(request: Value, backend: tauri::State<'_, Backend>) -> Result<Value, String> {
    let action = request
        .get("action")
        .and_then(Value::as_str)
        .ok_or("缺少操作")?;
    if !ACTIONS.contains(&action) {
        return Err("不支持的操作".into());
    }
    let bridge = backend.bridge.clone();
    tauri::async_runtime::spawn_blocking(move || {
        bridge
            .lock()
            .map_err(|_| "设备后台繁忙".to_string())?
            .call(request)
    })
    .await
    .map_err(|_| "设备后台中断".to_string())?
}
#[tauri::command]
async fn import_gpx(backend: tauri::State<'_, Backend>) -> Result<Value, String> {
    let bridge = backend.bridge.clone();
    tauri::async_runtime::spawn_blocking(move || {
        let Some(path) = rfd::FileDialog::new()
            .add_filter("GPX 路线", &["gpx"])
            .pick_file()
        else {
            return Ok(json!({"cancelled":true}));
        };
        let size = std::fs::metadata(&path)
            .map_err(|_| "无法读取 GPX 文件")?
            .len();
        if size > 20_000_000 {
            return Err("GPX 超过 20 MB，请先简化轨迹".into());
        }
        let text = std::fs::read_to_string(&path).map_err(|_| "无法读取 GPX，请使用 UTF-8 编码")?;
        let name = path
            .file_name()
            .and_then(|x| x.to_str())
            .unwrap_or("路线.gpx");
        bridge
            .lock()
            .map_err(|_| "设备后台繁忙".to_string())?
            .call(json!({"action":"import","name":name,"text":text}))
    })
    .await
    .map_err(|_| "导入操作中断".to_string())?
}
// Poll on the native side as well, so a minimized or throttled WebView can
// still get a completion notification. Only a completed engine session counts.
#[cfg(windows)]
fn monitor_completion(app: tauri::AppHandle) {
    use tauri_plugin_notification::NotificationExt;
    std::thread::spawn(move || {
        let mut notified = None::<String>;
        loop {
            std::thread::sleep(std::time::Duration::from_secs(1));
            let backend = app.state::<Backend>();
            if backend.closing.load(Ordering::SeqCst) {
                continue;
            }
            let result = backend
                .bridge
                .try_lock()
                .ok()
                .and_then(|mut bridge| bridge.call(json!({"action":"state"})).ok());
            let Some(reply) = result else { continue };
            let session = &reply["state"]["session"];
            if session["kind"] != "route" || session["completed"] != true {
                continue;
            }
            let Some(started) = session["started"].as_str() else {
                continue;
            };
            if notified.as_deref() == Some(started) {
                continue;
            }
            notified = Some(started.to_owned());
            let _ = app
                .notification()
                .builder()
                .title("Bifrost")
                .body("回放已结束，请手动清除模拟定位。")
                .show();
        }
    });
}

fn main() {
    let builder = tauri::Builder::default();
    #[cfg(windows)]
    let builder = builder.plugin(tauri_plugin_notification::init());
    builder
        .setup(|app| {
            if let Some(window) = app.get_webview_window("main") {
                window.set_icon(tauri::include_image!("icons/icon.png"))?;
            }
            let bridge = Bridge::start(app.handle()).map_err(std::io::Error::other)?;
            app.manage(Backend {
                bridge: Arc::new(Mutex::new(bridge)),
                closing: AtomicBool::new(false),
            });
            #[cfg(windows)]
            monitor_completion(app.handle().clone());
            Ok(())
        })
        .invoke_handler(tauri::generate_handler![
            dispatch,
            import_gpx,
            exit_unconfirmed
        ])
        .on_window_event(|window, event| {
            if let tauri::WindowEvent::CloseRequested { api, .. } = event {
                api.prevent_close();
                let app = window.app_handle().clone();
                let state = app.state::<Backend>();
                if state.closing.swap(true, Ordering::SeqCst) {
                    return;
                }
                let bridge = state.bridge.clone();
                tauri::async_runtime::spawn_blocking(move || {
                    let result = bridge
                        .lock()
                        .map_err(|_| "后台不可用".to_string())
                        .and_then(|mut b| b.call(json!({"action":"shutdown"})));
                    if matches!(&result,Ok(v) if v["ok"]==true) {
                        app.exit(0)
                    } else {
                        app.state::<Backend>()
                            .closing
                            .store(false, Ordering::SeqCst);
                        let _ = app.emit(
                            "shutdown-error",
                            "尚未确认清除，请连接原手机并停止清除后退出。恢复记录已保留。",
                        );
                    }
                });
            }
        })
        .run(tauri::generate_context!())
        .expect("Bifrost desktop runtime failed");
}
