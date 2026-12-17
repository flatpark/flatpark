# Muteki plugin extensions, sourced by muteki-wrapper and muteki-plugins.
#
# A plugin is a Flatpak extension named codes.muteki.Muteki.Plugin.<Name>.
# Flatpak mounts each installed plugin at /app/lib/muteki-plugins/<Name>, so
# any number of plugins can be installed at once. A plugin exposes its files
# through two folders of its own, both optional:
#
#   plugin/  small files from the plugin's registry entry (launcher scripts)
#   extra/   the upstream payload, as the plugin's apply_extra unpacked it
#
# and in each of them these folders, all optional:
#
#   bin/           added to PATH
#   lib/           added to LD_LIBRARY_PATH
#   python/        added to PYTHONPATH
#   node_modules/  added to NODE_PATH
#
# plugin/ comes before extra/, so a launcher in plugin/bin can wrap the
# upstream binary of the same name. Plugins are taken in name order, and all
# of them come before what was already on these paths. MUTEKI_PLUGINS lists
# the names of the installed plugins.

MUTEKI_PLUGIN_DIR=/app/lib/muteki-plugins

muteki_plugins_setup() {
    _mp_bin='' _mp_lib='' _mp_py='' _mp_node='' _mp_names=''
    for _mp_dir in "$MUTEKI_PLUGIN_DIR"/*; do
        [ -d "$_mp_dir" ] || continue
        _mp_names="$_mp_names ${_mp_dir##*/}"
        for _mp_root in "$_mp_dir/plugin" "$_mp_dir/extra"; do
            [ -d "$_mp_root" ] || continue
            if [ -d "$_mp_root/bin" ]; then _mp_bin="$_mp_bin:$_mp_root/bin"; fi
            if [ -d "$_mp_root/lib" ]; then _mp_lib="$_mp_lib:$_mp_root/lib"; fi
            if [ -d "$_mp_root/python" ]; then _mp_py="$_mp_py:$_mp_root/python"; fi
            if [ -d "$_mp_root/node_modules" ]; then _mp_node="$_mp_node:$_mp_root/node_modules"; fi
        done
    done
    # ${x#:} drops the leading colon; a path with nothing to add is left alone.
    if [ -n "$_mp_bin" ]; then PATH="${_mp_bin#:}${PATH:+:$PATH}"; export PATH; fi
    if [ -n "$_mp_lib" ]; then LD_LIBRARY_PATH="${_mp_lib#:}${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"; export LD_LIBRARY_PATH; fi
    if [ -n "$_mp_py" ]; then PYTHONPATH="${_mp_py#:}${PYTHONPATH:+:$PYTHONPATH}"; export PYTHONPATH; fi
    if [ -n "$_mp_node" ]; then NODE_PATH="${_mp_node#:}${NODE_PATH:+:$NODE_PATH}"; export NODE_PATH; fi
    MUTEKI_PLUGINS="${_mp_names# }"
    export MUTEKI_PLUGINS
    unset _mp_bin _mp_lib _mp_py _mp_node _mp_names _mp_dir _mp_root
}
