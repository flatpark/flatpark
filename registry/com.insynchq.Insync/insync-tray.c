/* Loaded into Insync with LD_PRELOAD by the wrapper, for its tray icon.
 * Two Qt 5 functions are replaced; nothing else in Insync or Qt is changed.
 *
 * 1. The icons. Insync's tray code calls
 *    QIcon::setThemeSearchPaths(["/usr/share/icons/"]) and then looks up its
 *    tray icons (insync-normal, insync-syncing, ...) and its window icon in
 *    the hicolor theme there. Inside the sandbox /usr is the runtime, which
 *    doesn't have them, so the tray item has no icon. Here that call does
 *    nothing: Qt keeps its default icon search paths, which follow
 *    XDG_DATA_DIRS, and the wrapper puts the icons from Insync's own .deb
 *    (unpacked to /app/extra/share/icons) first there.
 *
 * 2. The tray item's bus name. Qt 5 names it
 *    org.kde.StatusNotifierItem-<QCoreApplication::applicationPid()>-<n>, and
 *    every Flatpak app is PID 2, so another sandboxed tray app can already
 *    own ...-2-1; Qt then gives up and Insync, which lives in the tray, has
 *    none. applicationPid() returns a fixed number instead, and the manifest
 *    grants exactly that name. In Insync's Qt 5.15.2 it is called only by
 *    QDBusTrayIcon's constructor (in the xcb, Wayland and gtk3 plugins) and by
 *    the QML engine's perf map, which is off unless QV4_PROFILE_WRITE_PERF_MAP
 *    is set; _NET_WM_PID comes from getpid(). getpid() and the PID the kernel
 *    sees are untouched.
 *
 * Both symbols carry Qt's Qt_5 version (insync-tray.map), so they bind in
 * place of Qt's for the versioned references from PySide2 and the platform
 * plugins. */

/* void QIcon::setThemeSearchPaths(const QStringList &) */
void _ZN5QIcon19setThemeSearchPathsERK11QStringList(const void *paths)
{
    (void)paths;
}

/* static qint64 QCoreApplication::applicationPid() */
long long _ZN16QCoreApplication14applicationPidEv(void)
{
    return 4679; /* "INSY" on a phone keypad; keep in step with --own-name */
}
