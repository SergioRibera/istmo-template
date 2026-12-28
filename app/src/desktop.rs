//! Desktop runtime. There is no Kotlin / Swift side on desktop, so the
//! plugins either run as Rust hosts in-process or are answered by the
//! small emulator below.

use std::sync::Arc;

use istmo::plugins::{DocumentsPublisher, Startup};
use istmo::{Envelope, Frame, IstmoError, Runtime, RuntimeConfig, RuntimeInit};
{% if plugin_autostart %}use istmo_autostart::{AutostartHost, AutostartPublisher, DesktopAutostart};
{% endif %}{% if plugin_barcode_scanner %}use istmo_barcode_scanner::{BarcodeScannerHost, DesktopBarcodeScanner};
{% endif %}{% if plugin_biometric %}use istmo_biometric::{BiometricHost, DesktopBiometric};
{% endif %}{% if plugin_camera %}use istmo_camera::{CameraHost, DesktopCameraFactory};
{% endif %}{% if plugin_clipboard %}use istmo_clipboard::{ClipboardHost, DesktopClipboard};
{% endif %}{% if plugin_data_store %}use istmo_data_store::{DataStoreHost, DesktopDataStoreFactory};
{% endif %}{% if plugin_file_picker %}use istmo_file_picker::{DesktopFilePicker, FilePickerHost};
{% endif %}{% if plugin_launcher_actions %}use istmo_launcher_actions::{DesktopLauncherActions, LauncherActionsHost};
{% endif %}{% if plugin_live_activity %}use istmo_live_activity::{LiveActivityHost, UnavailableLiveActivity};
{% endif %}{% if plugin_notifications %}use istmo_notifications::{DesktopNotifications, NotificationsHost};
{% endif %}{% if plugin_opener %}use istmo_opener::{DesktopOpener, OpenerHost};
{% endif %}{% if plugin_share %}use istmo_share::{DesktopShare, ShareHost};
{% endif %}{% if plugin_tray %}use istmo_tray::plugin::{DesktopTray, TrayHost};
{% endif %}{% if plugin_web_auth %}use istmo_web_auth::{WebAuthHost, desktop::DesktopWebAuth};
{% endif %}{% if plugin_webview %}use istmo_webview::{
    WebViewHost,
    desktop::{DesktopOptions, DesktopWebViewFactory},
};
{% endif %}
/// The running desktop shell.
#[derive(Debug)]
pub struct Desktop {
    /// The process-wide runtime.
    pub runtime: Arc<Runtime>,
    /// Receives the files and links of later launches while it lives.
    _launches: Option<DocumentsPublisher>,
}

/// Start the desktop runtime: publish the launch arguments, register the
/// Rust hosts and answer every other outbound call on a background thread.
///
/// `None` when another instance already runs: it took the files and links
/// of this launch, and this process should exit.
///
/// The runtime is installed process-wide, as on mobile, so
/// `Runtime::global()` and the clients' `acquire()` constructors work the
/// same in every shell.
pub fn start() -> Result<Option<Desktop>, IstmoError> {
    let RuntimeInit { runtime, outbound } = Runtime::init(RuntimeConfig::inline())?;

{% if plugin_autostart %}    // Tells a start at login apart and takes its marker off the arguments.
    let autostart = istmo_autostart::autostart_config!();
    let arguments = AutostartPublisher::install(&runtime, &autostart, std::env::args_os().skip(1))?;
{% else %}    let arguments = std::env::args_os().skip(1);
{% endif %}    // Files go to the `Documents` queue and links to `DeepLinks`. With a
    // `[[app.document_type]]` or `[[app.url_scheme]]` in istmo.toml the app
    // is single-instance: a later launch hands its own to this one.
    let key = istmo::single_instance!();
    let launches = match DocumentsPublisher::start(&runtime, arguments, key.as_ref()) {
        Ok(Startup::Forwarded) => return Ok(None),
        Ok(Startup::Primary(publisher)) => Some(publisher),
        Err(err) => {
            log::warn!("launch arguments and later launches are not handled: {err}");
            None
        }
    };
{% if desktop_hosts %}
    // Local hosts answer in-process; their calls never reach `outbound`.
{% endif %}{% if plugin_autostart %}    runtime.register_host(AutostartHost::new(DesktopAutostart::new(autostart)));
{% endif %}{% if plugin_barcode_scanner %}    runtime.register_host(BarcodeScannerHost::new(DesktopBarcodeScanner));
{% endif %}{% if plugin_biometric %}    runtime.register_host(BiometricHost::new(DesktopBiometric::default()));
{% endif %}{% if plugin_camera %}    runtime.register_host(CameraHost::new(DesktopCameraFactory));
{% endif %}{% if plugin_clipboard %}    runtime.register_host(ClipboardHost::new(DesktopClipboard::default()));
{% endif %}{% if plugin_data_store %}    runtime.register_host(DataStoreHost::new(DesktopDataStoreFactory));
{% endif %}{% if plugin_file_picker %}    let file_picker = DesktopFilePicker::new();
    // Forgets a picked file's path once the client drops its handle.
    file_picker.install_release_hook(&runtime);
    runtime.register_host(FilePickerHost::new(file_picker));
{% endif %}{% if plugin_launcher_actions %}    runtime.register_host(LauncherActionsHost::new(
        DesktopLauncherActions::default().with_desktop_id("{{bundle_id}}"),
    ));
{% endif %}{% if plugin_live_activity %}    // Phones only: every call reports it.
    runtime.register_host(LiveActivityHost::new(UnavailableLiveActivity));
{% endif %}{% if plugin_notifications %}    let notifications = DesktopNotifications::default();
    runtime.register_host(NotificationsHost::new(notifications.clone()));
    // Delivers missed reminders and the tap that launched the app now,
    // instead of on the first call.
    notifications.attach(&runtime);
{% endif %}{% if plugin_opener %}    runtime.register_host(OpenerHost::new(DesktopOpener::default()));
{% endif %}{% if plugin_share %}    // The share sheet opens over a window the app registers with
    // `istmo_window::WindowRegistry`.
    match DesktopShare::with_global_registry() {
        Ok(share) => runtime.register_host(ShareHost::new(share)),
        Err(err) => log::warn!("no desktop share sheet: {err}"),
    }
{% endif %}{% if plugin_tray %}    runtime.register_host(TrayHost::new(DesktopTray::default()));
{% endif %}{% if plugin_web_auth %}    runtime.register_host(WebAuthHost::new(DesktopWebAuth::new(&runtime)));
{% endif %}{% if plugin_webview %}    // Embedded views sit in a window the app registers with
    // `istmo_window::WindowRegistry`; views in their own window need nothing.
    runtime.register_host(WebViewHost::new(DesktopWebViewFactory::new(
        &runtime,
        DesktopOptions::default(),
    )));
{% endif %}
    let emulator = Arc::clone(&runtime);
    let spawned = std::thread::Builder::new()
        .name("desktop-emulator".into())
        .spawn(move || {
            while let Ok(envelope) = outbound.recv() {
                emulate(&emulator, envelope);
            }
        });
    if let Err(err) = spawned {
        log::error!("cannot start the desktop emulator: {err}");
    }
    Ok(Some(Desktop {
        runtime,
        _launches: launches,
    }))
}

/// Answer a frame meant for a native backend that does not exist on
/// desktop. Match on `plugin_id` / `method` to emulate one, encoding the
/// return value with `istmo::codec::encode`.
fn emulate(runtime: &Arc<Runtime>, envelope: Envelope) {
    let (call_id, what) = match envelope.frame {
        Frame::Call {
            call_id,
            plugin_id,
            method,
            ..
        } => (call_id, format!("{plugin_id}::{method}")),
        Frame::CreateInstance {
            call_id, plugin_id, ..
        } => (call_id, format!("{plugin_id} instance")),
        other => {
            log::debug!("desktop emulator ignores {other:?}");
            return;
        }
    };
    log::warn!("{what} has no desktop backend; failing the call");
    // An empty error payload reaches the caller as
    // `IstmoError::PluginError` instead of leaving it waiting forever.
    let reply = Envelope::new(Frame::Respond {
        call_id,
        result: Err(Vec::new()),
    });
    if let Err(err) = runtime.dispatch_inbound(reply) {
        log::debug!("desktop emulator reply for {what} dropped: {err}");
    }
}
