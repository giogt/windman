# Windman developer and lifecycle recipes. Run `just` to list them.

repo_dir := justfile_directory()
home_dir := env_var("HOME")

# Executable name (lowercase, per Unix convention); display_name is the
# capitalized user-visible app name used for the .app bundle.
app_name := "windman"
display_name := "Windman"
bundle_id := "com.local.windman"
agent_label := "com.local.windman"
sign_identity := env_var_or_default("CODESIGN_IDENTITY", "-")

dev_app := repo_dir + "/build/" + display_name + ".app"
install_dir := env_var_or_default("WINDMAN_INSTALL_DIR", home_dir + "/Applications")
installed_app := install_dir + "/" + display_name + ".app"
installed_executable := installed_app + "/Contents/MacOS/" + app_name
launch_agents_dir := home_dir + "/Library/LaunchAgents"
installed_plist := launch_agents_dir + "/com.local.windman.plist"
plist_template := repo_dir + "/launchd/com.local.windman.plist"
logs_dir := home_dir + "/Library/Logs/windman"
stdout_log := logs_dir + "/windman.out.log"
stderr_log := logs_dir + "/windman.err.log"

# Show the available recipes.
help:
    @just --list

# Run the Swift test suite.
test:
    swift test

# Run tests, then build and verify the signed development app.
check: test sign

# Build an unsigned release app at build/Windman.app.
build: _build-app

# Build, sign, and verify the development app at build/Windman.app.
sign: build
    #!/bin/bash
    set -euo pipefail
    codesign --force --sign "{{sign_identity}}" --identifier "{{bundle_id}}" "{{dev_app}}"
    codesign --verify --strict --verbose=2 "{{dev_app}}"

# Build, sign, and run the development app in the foreground (Ctrl-C stops it).
run: sign
    #!/bin/bash
    set -euo pipefail
    uid="$(id -u)"
    if launchctl print "gui/$uid/{{agent_label}}" >/dev/null 2>&1; then
        echo "The Windman LaunchAgent is loaded. Run 'just stop' before 'just run'." >&2
        exit 1
    fi
    echo "Running {{dev_app}} in the foreground. Press Ctrl-C to stop."
    exec "{{dev_app}}/Contents/MacOS/{{app_name}}"

# Build, sign, install, and start the background LaunchAgent.
install: sign
    #!/bin/bash
    set -euo pipefail

    install_dir="{{install_dir}}"
    app="{{installed_app}}"
    plist="{{installed_plist}}"
    case "$install_dir" in
        /*) ;;
        *)
            echo "WINDMAN_INSTALL_DIR must be an absolute path: $install_dir" >&2
            exit 1
            ;;
    esac

    uid="$(id -u)"
    domain="gui/$uid"
    label="{{agent_label}}"

    if launchctl print "$domain/$label" >/dev/null 2>&1; then
        launchctl bootout "$domain/$label"
    fi

    mkdir -p "$install_dir" "{{launch_agents_dir}}" "{{logs_dir}}"
    config_file="{{home_dir}}/.config/windman/config.toml"
    if [[ ! -f "$config_file" ]]; then
        mkdir -p "${config_file%/*}"
        cp "{{repo_dir}}/config.example.toml" "$config_file"
        echo "Seeded example config at $config_file"
    fi
    rm -rf "$app"
    cp -R "{{dev_app}}" "$app"
    touch "{{stdout_log}}" "{{stderr_log}}"

    executable="$app/Contents/MacOS/{{app_name}}"

    xml_escape() {
        local value="$1"
        value="${value//&/&amp;}"
        value="${value//</&lt;}"
        value="${value//>/&gt;}"
        printf '%s' "$value"
    }

    executable_xml="$(xml_escape "$executable")"
    stdout_xml="$(xml_escape "{{stdout_log}}")"
    stderr_xml="$(xml_escape "{{stderr_log}}")"

    tmp_plist="$plist.tmp.$$"
    trap 'rm -f "$tmp_plist"' EXIT
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line//__WINDMAN_EXECUTABLE__/$executable_xml}"
        line="${line//__WINDMAN_STDOUT_LOG__/$stdout_xml}"
        line="${line//__WINDMAN_STDERR_LOG__/$stderr_xml}"
        printf '%s\n' "$line"
    done < "{{plist_template}}" > "$tmp_plist"
    plutil -lint "$tmp_plist" >/dev/null
    mv "$tmp_plist" "$plist"
    trap - EXIT

    launchctl enable "$domain/$label"
    launchctl bootstrap "$domain" "$plist"

    echo "Installed {{display_name}} at $app"
    echo "Loaded LaunchAgent $label."
    echo "macOS 27.3+: add $app under System Settings > Privacy & Security > System & App Protection Override (+ > Override System Protections), then run 'just restart'."
    echo "Earlier macOS: grant Accessibility (or Device Control and Data Access on 27.0-27.2), then run 'just restart'."

# Load and start the installed LaunchAgent without rebuilding.
start:
    #!/bin/bash
    set -euo pipefail

    executable="{{installed_executable}}"
    plist="{{installed_plist}}"
    if [[ ! -x "$executable" || ! -f "$plist" ]]; then
        echo "Windman is not installed. Run 'just install' first." >&2
        exit 1
    fi

    uid="$(id -u)"
    domain="gui/$uid"
    label="{{agent_label}}"

    if launchctl print "$domain/$label" >/dev/null 2>&1; then
        echo "The Windman LaunchAgent is already loaded."
        exit 0
    fi

    plutil -lint "$plist" >/dev/null
    launchctl enable "$domain/$label"
    launchctl bootstrap "$domain" "$plist"
    echo "Started the Windman LaunchAgent."

# Reload the installed LaunchAgent without rebuilding (use after granting window-control permission).
restart:
    #!/bin/bash
    set -euo pipefail

    executable="{{installed_executable}}"
    plist="{{installed_plist}}"
    if [[ ! -x "$executable" || ! -f "$plist" ]]; then
        echo "Windman is not installed. Run 'just install' first." >&2
        exit 1
    fi

    uid="$(id -u)"
    domain="gui/$uid"
    label="{{agent_label}}"

    plutil -lint "$plist" >/dev/null
    if launchctl print "$domain/$label" >/dev/null 2>&1; then
        launchctl bootout "$domain/$label"
    fi
    launchctl enable "$domain/$label"
    launchctl bootstrap "$domain" "$plist"
    echo "Restarted the Windman LaunchAgent."

# Stop and disable the installed LaunchAgent, leaving its files in place.
stop:
    #!/bin/bash
    set -euo pipefail

    uid="$(id -u)"
    domain="gui/$uid"
    label="{{agent_label}}"

    if launchctl print "$domain/$label" >/dev/null 2>&1; then
        launchctl bootout "$domain/$label"
        echo "Stopped the Windman LaunchAgent."
    else
        echo "The Windman LaunchAgent is already stopped."
    fi

    if [[ -f "{{installed_plist}}" ]]; then
        launchctl disable "$domain/$label"
    fi

# Show installed paths, signature validity, and LaunchAgent state.
status:
    #!/bin/bash
    set -euo pipefail

    app="{{installed_app}}"
    plist="{{installed_plist}}"

    echo "Bundle ID:     {{bundle_id}}"
    if [[ -d "$app" ]]; then
        echo "Installed app: $app"
        if codesign --verify --strict "$app" >/dev/null 2>&1; then
            echo "Signature:     valid"
        else
            echo "Signature:     invalid"
        fi
    else
        echo "Installed app: $app (not installed)"
        echo "Signature:     n/a"
    fi

    if [[ -f "$plist" ]]; then
        echo "LaunchAgent:   $plist (installed)"
    else
        echo "LaunchAgent:   $plist (not installed)"
    fi

    uid="$(id -u)"
    domain="gui/$uid"
    label="{{agent_label}}"
    if info="$(launchctl print "$domain/$label" 2>/dev/null)"; then
        state="$(printf '%s\n' "$info" | awk '/^[[:space:]]*state = / { sub(/^[[:space:]]*state = /, ""); print; exit }')"
        pid="$(printf '%s\n' "$info" | awk '/^[[:space:]]*pid = / { sub(/^[[:space:]]*pid = /, ""); print; exit }')"
        detail=""
        if [[ -n "$state" && -n "$pid" ]]; then
            detail=" ($state, pid $pid)"
        elif [[ -n "$state" ]]; then
            detail=" ($state)"
        elif [[ -n "$pid" ]]; then
            detail=" (pid $pid)"
        fi
        echo "Service:       loaded$detail"
    else
        echo "Service:       not loaded"
    fi

    if [[ -d "{{logs_dir}}" ]]; then
        echo "Logs:          {{logs_dir}}"
    else
        echo "Logs:          {{logs_dir}} (not created)"
    fi

# Follow the installed LaunchAgent's stdout and stderr logs.
logs:
    #!/bin/bash
    set -euo pipefail
    if [[ ! -d "{{logs_dir}}" ]]; then
        echo "No windman logs found at {{logs_dir}}. Run 'just install' first." >&2
        exit 1
    fi
    touch "{{stdout_log}}" "{{stderr_log}}"
    exec tail -n 20 -f "{{stdout_log}}" "{{stderr_log}}"

# Stop and remove the installed app, LaunchAgent, logs, and window-control permission entry.
uninstall:
    #!/bin/bash
    set -euo pipefail

    install_dir="{{install_dir}}"
    case "$install_dir" in
        /*) ;;
        *)
            echo "WINDMAN_INSTALL_DIR must be an absolute path: $install_dir" >&2
            exit 1
            ;;
    esac

    uid="$(id -u)"
    domain="gui/$uid"
    label="{{agent_label}}"

    if launchctl print "$domain/$label" >/dev/null 2>&1; then
        launchctl bootout "$domain/$label"
    fi

    rm -f "{{installed_plist}}"
    rm -rf "{{installed_app}}"
    rm -rf "{{logs_dir}}"

    if command -v tccutil >/dev/null 2>&1; then
        tccutil reset Accessibility "{{bundle_id}}" >/dev/null 2>&1 || true
    fi

    echo "Uninstalled {{display_name}}."

# Remove development build output (.build/ and build/); leaves installed files alone.
clean:
    @rm -rf "{{repo_dir}}/.build" "{{repo_dir}}/build"

_build-app:
    #!/bin/bash
    set -euo pipefail
    cd "{{repo_dir}}"
    swift build -c release
    bin_path="$(swift build -c release --show-bin-path)"
    rm -rf "{{dev_app}}"
    mkdir -p "{{dev_app}}/Contents/MacOS"
    cp "$bin_path/{{app_name}}" "{{dev_app}}/Contents/MacOS/{{app_name}}"
    cp Resources/Info.plist "{{dev_app}}/Contents/Info.plist"
    printf 'APPL????' > "{{dev_app}}/Contents/PkgInfo"
