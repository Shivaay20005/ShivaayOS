# shellcheck shell=bash
# ShivaayOS interactive bash profile snippet.
# Sourced from /etc/bash.bashrc inside a marker block; safe to source twice.

# Only touch interactive shells.
case "$-" in
  *i*) ;;
  *) return 0 ;;
esac

# ---------- Prompt: cyan/saffron, git-aware, no external dependencies ----------
__shivaay_git_branch() {
  local branch
  branch="$(git symbolic-ref --quiet --short HEAD 2>/dev/null \
    || git rev-parse --short HEAD 2>/dev/null)" || return 0
  printf ' (%s)' "$branch"
}

__shivaay_prompt() {
  local exit_code="$?"
  local cyan='\[\e[38;2;34;211;238m\]'
  local saffron='\[\e[38;2;255;153;51m\]'
  local green='\[\e[38;2;95;215;95m\]'
  local red='\[\e[38;2;255;95;95m\]'
  local dim='\[\e[38;2;110;125;150m\]'
  local reset='\[\e[0m\]'
  local status=''

  if [ "$exit_code" -ne 0 ]; then
    status="${red}[${exit_code}]${reset} "
  fi

  if [ "$(id -u)" -eq 0 ]; then
    PS1="${status}${saffron}\u@\h${reset} ${dim}ShivaayOS${reset} ${cyan}\w${reset}${green}\$(__shivaay_git_branch)${reset}\n${saffron}#${reset} "
  else
    PS1="${status}${cyan}\u@\h${reset} ${dim}ShivaayOS${reset} ${saffron}\w${reset}${green}\$(__shivaay_git_branch)${reset}\n${saffron}\$${reset} "
  fi
}

case "$TERM" in
  xterm-color|xterm-color*|xterm-256color|screen-256color|tmux-256color|alacritty|kitty|foot|xterm-kitty|*-direct)
    PROMPT_COMMAND="__shivaay_prompt${PROMPT_COMMAND:+; $PROMPT_COMMAND}"
    ;;
  *)
    PROMPT_COMMAND="__shivaay_prompt${PROMPT_COMMAND:+; $PROMPT_COMMAND}"
    ;;
esac

# ---------- History quality-of-life ----------
HISTSIZE=50000
HISTFILESIZE=100000
HISTCONTROL=ignoreboth:erasedups
shopt -s histappend checkwinsize 2>/dev/null || true

# ---------- Completion ----------
if ! shopt -oq posix 2>/dev/null; then
  if [ -f /usr/share/bash-completion/bash_completion ]; then
    # shellcheck disable=SC1091
    . /usr/share/bash-completion/bash_completion
  elif [ -f /etc/bash_completion ]; then
    # shellcheck disable=SC1091
    . /etc/bash_completion
  fi
fi

# ---------- Aliases: navigation & files ----------
alias ll='ls -alF'
alias la='ls -A'
alias l='ls -CF'
alias lt='ls -lt | head -20'
alias ..='cd ..'
alias ...='cd ../..'
alias ....='cd ../../..'
alias c='clear'
alias h='history | tail -30'
alias path='echo -e "${PATH//:/\\n}"'
alias ports='ss -tulpn'
alias myip='hostname -I'
alias df='df -h'
alias free='free -h'

# ---------- Aliases: ShivaayOS tools ----------
alias sysinfo='shivaay fetch'
alias doctor='shivaay doctor'
alias focus='shivaay study start 25 --block'
alias update='sudo apt update && sudo apt full-upgrade -y && flatpak update -y'

# ---------- Aliases: development ----------
alias gs='git status'
alias ga='git add'
alias gc='git commit -m'
alias gp='git push'
alias gl='git log --oneline --graph --decorate -20'
alias gd='git diff'
alias gco='git checkout'
alias gb='git branch'
alias py='python3'
alias serve='python3 -m http.server 8000'
alias venv='python3 -m venv .venv && . .venv/bin/activate'
alias pipu='pip3 install --user --upgrade'
alias mk='make'
alias cm='cmake -S . -B build'
alias cmb='cmake --build build'
alias jc='javac'
alias jr='java'
alias dk='docker'
alias dkc='docker compose'
alias sq='sqlite3'
alias jqfmt='jq .'
alias tree2='find . -maxdepth 2 -not -path "*/.*" | sort'
alias ff='fzf --preview "head -50 {}"'

# ---------- Functions ----------
mkcd() {
  if [ $# -eq 0 ]; then
    echo "usage: mkcd <directory>" >&2
    return 2
  fi
  mkdir -p -- "$1" && cd -- "$1" || return 1
}

extract() {
  if [ $# -eq 0 ] || [ ! -f "$1" ]; then
    echo "usage: extract <archive>" >&2
    return 2
  fi
  case "$1" in
    *.tar.bz2|*.tbz2) tar xjf "$1" ;;
    *.tar.gz|*.tgz)   tar xzf "$1" ;;
    *.tar.xz|*.txz)   tar xJf "$1" ;;
    *.tar)            tar xf "$1" ;;
    *.zip)            unzip "$1" ;;
    *.7z)             7z x "$1" ;;
    *.rar)            unrar x "$1" ;;
    *) echo "extract: unsupported archive type: $1" >&2; return 1 ;;
  esac
}

gclone() {
  if [ $# -lt 1 ]; then
    echo "usage: gclone <repo-url> [dir]" >&2
    return 2
  fi
  local url="$1"
  local dir="${2:-$(basename "$url" .git)}"
  git clone "$url" "$dir" && cd -- "$dir" || return 1
}

cheat() {
  if [ $# -eq 0 ]; then
    shivaay cheatsheet --help
    return 0
  fi
  shivaay cheatsheet "$@"
}

# Ctrl+Shift+C style niceties are handled by the terminal; nothing else to do.
export EDITOR="${EDITOR:-nano}"
export VISUAL="${VISUAL:-$EDITOR}"
export PAGER="${PAGER:-less}"
export LESS="-R -F -X"
