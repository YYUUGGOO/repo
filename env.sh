# Source this file from bash or zsh:  . /path/to/IosTweaks/env.sh
# It is sourced, so it deliberately does NOT use `set -e`.

export THEOS="${THEOS:-$HOME/theos}"

# GNU make 4.x from Homebrew (macOS ships GNU make 3.81, which Theos does not like).
_iostweaks_gnubin="${IOSTWEAKS_MAKE_GNUBIN:-/opt/homebrew/opt/make/libexec/gnubin}"
if [ -d "$_iostweaks_gnubin" ]; then
    case ":$PATH:" in
        *":$_iostweaks_gnubin:"*) ;;                       # already present, do nothing
        *) export PATH="$_iostweaks_gnubin:$PATH" ;;
    esac
fi
unset _iostweaks_gnubin

# Workspace Python venv (Frida 17.32.1, frida-tools 14.13.2). Prepend its bin/ to PATH
# so `frida` resolves to the pinned version, ahead of the global Frida 16.3.3.
_iostweaks_venv_bin="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd)/.venv/bin"
if [ -d "$_iostweaks_venv_bin" ]; then
    case ":$PATH:" in
        *":$_iostweaks_venv_bin:"*) ;;
        *) export PATH="$_iostweaks_venv_bin:$PATH" ;;
    esac
fi
unset _iostweaks_venv_bin
