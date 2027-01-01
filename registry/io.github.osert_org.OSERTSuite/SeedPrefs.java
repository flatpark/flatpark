import java.util.prefs.BackingStoreException;
import java.util.prefs.Preferences;

/**
 * First-launch setup for OSERT Suite, run by the wrapper.
 *
 * Upstream renamed Open Suite and its preferences node from "opensuite.v1" to
 * "osertsuite.v1" without carrying the old one over. Copies moved over from
 * io.github.open_web_security.OpenSuite by the end-of-life rebase still have
 * the old node; copy it to the new one once, if the new one does not exist yet.
 *
 * Then seed "Allow OSERT Suite's browser to run without a sandbox": Chromium's
 * namespace sandbox cannot start inside Flatpak. The setting remains visible
 * and changeable in Settings > Tools > Browser.
 */
public class SeedPrefs {
    public static void main(String[] args) throws Exception {
        Preferences root = Preferences.userRoot();
        if (!root.nodeExists("osertsuite.v1") && root.nodeExists("opensuite.v1")) {
            copy(root.node("opensuite.v1"), root.node("osertsuite.v1"));
        }
        Preferences prefs = root.node("osertsuite.v1");
        if (prefs.get("browser.noSandbox", null) == null) {
            prefs.put("browser.noSandbox", "true");
        }
        prefs.flush();
    }

    private static void copy(Preferences from, Preferences to) throws BackingStoreException {
        for (String key : from.keys()) {
            to.put(key, from.get(key, ""));
        }
        for (String child : from.childrenNames()) {
            copy(from.node(child), to.node(child));
        }
    }
}
