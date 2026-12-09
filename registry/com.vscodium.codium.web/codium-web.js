#!/usr/bin/gjs -m

import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import Gtk from 'gi://Gtk?version=4.0';
import WebKit from 'gi://WebKit?version=6.0';
import { programArgs, programInvocationName } from 'system';

const APP_ID = 'com.vscodium.codium.web';
const TITLE = 'VSCodium (Electron-free)';
const HOST = '/app/extra/reh-web';
const DATA = GLib.build_filenamev([GLib.get_user_data_dir(), 'codium-web']);
const STATE = GLib.build_filenamev([DATA, 'window.json']);

GLib.set_prgname(APP_ID);
Gio._promisify(Gio.DataInputStream.prototype, 'read_line_async', 'read_line_finish');
Gio._promisify(Gio.Subprocess.prototype, 'wait_async', 'wait_finish');

function readState() {
    try {
        const [, bytes] = GLib.file_get_contents(STATE);
        return JSON.parse(new TextDecoder().decode(bytes));
    } catch {
        return {};
    }
}

function workspaceQuery(query = '') {
    return query.split('&').filter(part => /^(folder|workspace)=/.test(part)).join('&');
}

function makeToken() {
    const random = Gio.File.new_for_path('/dev/urandom').read(null);
    try {
        const bytes = random.read_bytes(32, null).get_data();
        if (bytes.length !== 32)
            throw new Error('Could not generate the Web Host connection token.');
        return Array.from(bytes, byte => byte.toString(16).padStart(2, '0')).join('');
    } finally {
        random.close(null);
    }
}

const app = new Gtk.Application({ application_id: APP_ID });
app.connect('activate', () => {
    if (app.get_active_window()) {
        app.get_active_window().present();
        return;
    }

    const spinner = new Gtk.Spinner({ spinning: true, halign: Gtk.Align.CENTER, valign: Gtk.Align.CENTER });
    const window = new Gtk.ApplicationWindow({
        application: app,
        title: TITLE,
        default_width: 1200,
        default_height: 800,
        child: spinner,
    });
    window.present();

    let server = null;
    let tokenFile = null;
    let timeout = 0;
    let stopping = false;
    let origin = '';
    let port = 0;
    let workspace = '';
    const cancelled = new Gio.Cancellable();

    function removeTokenFile() {
        if (tokenFile) {
            tokenFile.delete(null);
            tokenFile = null;
        }
    }

    function stop() {
        if (stopping)
            return;
        stopping = true;
        cancelled.cancel();
        if (timeout) {
            GLib.Source.remove(timeout);
            timeout = 0;
        }
        server?.force_exit();
        try {
            removeTokenFile();
        } catch (error) {
            logError(error, 'Could not remove the Web Host token file');
        }
    }

    function fail(detail) {
        if (stopping)
            return;
        stop();
        spinner.stop();
        window.set_child(new Gtk.Label({ label: detail, wrap: true, justify: Gtk.Justification.CENTER }));
    }

    function saveState() {
        GLib.file_set_contents(STATE, JSON.stringify({ port, workspace }));
    }

    function isLocal(uri) {
        return uri === origin || uri.startsWith(origin + '/');
    }

    function openExternal(uri, action) {
        if (action.is_user_gesture() && /^https?:\/\//.test(uri))
            Gio.AppInfo.launch_default_for_uri_async(uri, null, null, (object, result) => {
                try {
                    Gio.AppInfo.launch_default_for_uri_finish(result);
                } catch (error) {
                    logError(error, 'Could not open the link');
                }
            });
    }

    function openWorkbench(token) {
        const view = new WebKit.WebView();
        view.connect('close', () => window.destroy());
        view.connect('decide-policy', (_view, decision, type) => {
            if (type === WebKit.PolicyDecisionType.RESPONSE &&
                decision.is_main_frame_main_resource() && !isLocal(decision.get_request().get_uri())) {
                decision.ignore();
                return true;
            }
            if (type !== WebKit.PolicyDecisionType.RESPONSE) {
                const action = decision.get_navigation_action();
                const uri = action.get_request().get_uri();
                if (action.get_navigation_type() === WebKit.NavigationType.LINK_CLICKED &&
                    !isLocal(uri) && /^https?:\/\//.test(uri)) {
                    decision.ignore();
                    openExternal(uri, action);
                    return true;
                }
            }
            return false;
        });
        view.connect('create', (_view, action) => {
            const uri = action.get_request().get_uri();
            if (isLocal(uri))
                view.load_uri(uri);
            else
                openExternal(uri, action);
            return null;
        });
        view.connect('notify::uri', () => {
            const uri = view.get_uri();
            if (!uri || !isLocal(uri))
                return;
            const parsed = GLib.Uri.parse(uri, GLib.UriFlags.ENCODED_QUERY);
            const next = workspaceQuery(parsed.get_query() ?? '');
            if (parsed.get_path() === '/' && next !== workspace) {
                workspace = next;
                saveState();
            }
        });
        view.connect('web-process-terminated', () => fail('The WebKit web process stopped. Reopen VSCodium to try again.'));
        window.set_child(view);
        view.load_uri(origin + '/?tkn=' + token + (workspace ? '&' + workspace : ''));
    }

    window.connect('close-request', () => {
        const view = window.get_child();
        if (view instanceof WebKit.WebView) {
            view.try_close();
            return true;
        }
        return false;
    });
    app.connect('shutdown', stop);

    async function start() {
        const previous = readState();
        // A stable origin lets WebKit reopen the workbench's browser storage.
        const preferredPort = Number.isInteger(previous?.port) && previous.port > 0 && previous.port <= 65535
            ? previous.port : 0;
        workspace = workspaceQuery(typeof previous?.workspace === 'string' ? previous.workspace : '');

        if (GLib.mkdir_with_parents(DATA, 0o700) !== 0)
            throw new Error('Could not create the VSCodium data directory.');
        const token = makeToken();
        let tokenStream;
        [tokenFile, tokenStream] = Gio.File.new_tmp('codium-web-XXXXXX');
        try {
            tokenStream.get_output_stream().write_all(new TextEncoder().encode(token), null);
        } finally {
            tokenStream.close(null);
        }

        // Invoke the bundled Node directly so the subprocess is the server itself.
        server = Gio.Subprocess.new([
            HOST + '/node', HOST + '/out/server-main.js',
            '--host=127.0.0.1', '--port=' + preferredPort,
            '--connection-token-file=' + tokenFile.get_path(),
            '--server-data-dir=' + DATA,
            '--accept-server-license-terms',
        ], Gio.SubprocessFlags.STDOUT_PIPE | Gio.SubprocessFlags.STDERR_SILENCE);

        void server.wait_async(null).then(() => fail('VSCodium Web Host stopped. Check that its local port is available.'));
        timeout = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, 30, () => {
            timeout = 0;
            fail('VSCodium Web Host did not become ready.');
            return GLib.SOURCE_REMOVE;
        });

        const output = new Gio.DataInputStream({ base_stream: server.get_stdout_pipe() });
        const decoder = new TextDecoder();
        // Keep draining stdout after startup. The upstream readiness line contains
        // the connection token, so do not forward the server's output to logs.
        for (;;) {
            const [bytes] = await output.read_line_async(GLib.PRIORITY_DEFAULT, cancelled);
            if (bytes === null)
                break;
            if (origin)
                continue;
            const ready = /^Web UI available at http:\/\/localhost:(\d+)\/?\?tkn=([^\s]+)$/.exec(decoder.decode(bytes));
            if (!ready || ready[2] !== token)
                continue;

            port = Number(ready[1]);
            origin = 'http://127.0.0.1:' + port;
            GLib.Source.remove(timeout);
            timeout = 0;
            removeTokenFile();
            saveState();
            openWorkbench(token);
        }
    }

    void start().catch(error => {
        if (!stopping) {
            logError(error, 'Could not start VSCodium Web Host');
            fail('Could not start VSCodium Web Host.');
        }
    });
});

app.run([programInvocationName, ...programArgs]);
