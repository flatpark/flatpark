import java.util.prefs.Preferences;

/**
 * Seeds Open Suite's "Allow Open Suite's browser to run without a sandbox"
 * setting on first launch. Chromium's namespace sandbox cannot start inside
 * Flatpak; the setting remains visible and changeable in Settings > Tools >
 * Browser.
 */
public class SeedPrefs {
    public static void main(String[] args) throws Exception {
        Preferences prefs = Preferences.userRoot().node("opensuite.v1");
        if (prefs.get("browser.noSandbox", null) == null) {
            prefs.put("browser.noSandbox", "true");
            prefs.flush();
        }
    }
}
