/* Loaded into Insync with LD_PRELOAD by the wrapper.
 *
 * Insync's tray code calls QIcon::setThemeSearchPaths(["/usr/share/icons/"])
 * and then looks up its tray icons (insync-normal, insync-syncing, ...) and
 * its window icon in the hicolor theme there. Inside the sandbox /usr is the
 * runtime, which doesn't have them, so the tray item has no icon. This library
 * defines that one Qt function as a no-op: Qt keeps its default icon search
 * paths, which follow XDG_DATA_DIRS, and the wrapper puts the icons from
 * Insync's own .deb (unpacked to /app/extra/share/icons) first there. Nothing
 * else in Insync or Qt is changed.
 *
 * The symbol carries Qt's Qt_5 version (insync-icon-paths.map), so it binds in
 * place of libQt5Gui's for PySide2's versioned reference. */

/* void QIcon::setThemeSearchPaths(const QStringList &) */
void _ZN5QIcon19setThemeSearchPathsERK11QStringList(const void *paths)
{
    (void)paths;
}
