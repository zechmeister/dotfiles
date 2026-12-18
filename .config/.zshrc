# If you come from bash you might have to change your $PATH.
# export PATH=$HOME/bin:$HOME/.local/bin:/usr/local/bin:$PATH

# Path to your Oh My Zsh installation.
export ZSH="$HOME/.oh-my-zsh"

# Set name of the theme to load --- if set to "random", it will
# load a random theme each time Oh My Zsh is loaded, in which case,
# to know which specific one was loaded, run: echo $RANDOM_THEME
# See https://github.com/ohmyzsh/ohmyzsh/wiki/Themes
ZSH_THEME="robbyrussell"

# Set list of themes to pick from when loading at random
# Setting this variable when ZSH_THEME=random will cause zsh to load
# a theme from this variable instead of looking in $ZSH/themes/
# If set to an empty array, this variable will have no effect.
# ZSH_THEME_RANDOM_CANDIDATES=( "robbyrussell" "agnoster" )

# Uncomment the following line to use case-sensitive completion.
# CASE_SENSITIVE="true"

# Uncomment the following line to use hyphen-insensitive completion.
# Case-sensitive completion must be off. _ and - will be interchangeable.
# HYPHEN_INSENSITIVE="true"

# Uncomment one of the following lines to change the auto-update behavior
# zstyle ':omz:update' mode disabled  # disable automatic updates
# zstyle ':omz:update' mode auto      # update automatically without asking
# zstyle ':omz:update' mode reminder  # just remind me to update when it's time

# Uncomment the following line to change how often to auto-update (in days).
# zstyle ':omz:update' frequency 13

# Uncomment the following line if pasting URLs and other text is messed up.
# DISABLE_MAGIC_FUNCTIONS="true"

# Uncomment the following line to disable colors in ls.
# DISABLE_LS_COLORS="true"

# Uncomment the following line to disable auto-setting terminal title.
# DISABLE_AUTO_TITLE="true"

# Uncomment the following line to enable command auto-correction.
# ENABLE_CORRECTION="true"

# Uncomment the following line to display red dots whilst waiting for completion.
# You can also set it to another string to have that shown instead of the default red dots.
# e.g. COMPLETION_WAITING_DOTS="%F{yellow}waiting...%f"
# Caution: this setting can cause issues with multiline prompts in zsh < 5.7.1 (see #5765)
# COMPLETION_WAITING_DOTS="true"

# Uncomment the following line if you want to disable marking untracked files
# under VCS as dirty. This makes repository status check for large repositories
# much, much faster.
# DISABLE_UNTRACKED_FILES_DIRTY="true"

# Uncomment the following line if you want to change the command execution time
# stamp shown in the history command output.
# You can set one of the optional three formats:
# "mm/dd/yyyy"|"dd.mm.yyyy"|"yyyy-mm-dd"
# or set a custom format using the strftime function format specifications,
# see 'man strftime' for details.
# HIST_STAMPS="mm/dd/yyyy"

# Would you like to use another custom folder than $ZSH/custom?
# ZSH_CUSTOM=/path/to/new-custom-folder

# Which plugins would you like to load?
# Standard plugins can be found in $ZSH/plugins/
# Custom plugins may be added to $ZSH_CUSTOM/plugins/
# Example format: plugins=(rails git textmate ruby lighthouse)
# Add wisely, as too many plugins slow down shell startup.
plugins=(git)

source $ZSH/oh-my-zsh.sh

# User configuration

# export MANPATH="/usr/local/man:$MANPATH"

# You may need to manually set your language environment
# export LANG=en_US.UTF-8

# Preferred editor for local and remote sessions
# if [[ -n $SSH_CONNECTION ]]; then
#   export EDITOR='vim'
# else
#   export EDITOR='nvim'
# fi

# Compilation flags
# export ARCHFLAGS="-arch $(uname -m)"

# Set personal aliases, overriding those provided by Oh My Zsh libs,
# plugins, and themes. Aliases can be placed here, though Oh My Zsh
# users are encouraged to define aliases within a top-level file in
# the $ZSH_CUSTOM folder, with .zsh extension. Examples:
# - $ZSH_CUSTOM/aliases.zsh
# - $ZSH_CUSTOM/macos.zsh
# For a full list of active aliases, run `alias`.
#
# Example aliases
# alias zshconfig="mate ~/.zshrc"
# alias ohmyzsh="mate ~/.oh-my-zsh"

# Lazy-load nvm: sourcing it slows every shell start by ~0.3 s.
export NVM_DIR="$HOME/.nvm"
node_versions=($NVM_DIR/versions/node/*(N/nOn))
(( $#node_versions )) && path=($node_versions[1]/bin $path)
unset node_versions
nvm() {
  unset -f nvm
  \. "$NVM_DIR/nvm.sh"
  nvm "$@"
}

alias vim="nvim"
alias tf="tofu"
alias p="pnpm"

# Git 
alias gs="git status"
alias gpa="git pull --autostash"

# custom tools
export PATH="$HOME/bin:$PATH"

# pyenv
if command -v pyenv >/dev/null 2>&1; then
  eval "$(pyenv init -)"
  if which pyenv-virtualenv-init > /dev/null 2>&1; then eval "$(pyenv virtualenv-init -)"; fi
fi

# Generated for envman. Do not edit.
[ -s "$HOME/.config/envman/load.sh" ] && source "$HOME/.config/envman/load.sh"

# The next line updates PATH for the Google Cloud SDK.
if [ -f "$HOME/projects/tf-gcp/google-cloud-sdk/path.zsh.inc" ]; then . "$HOME/projects/tf-gcp/google-cloud-sdk/path.zsh.inc"; fi

# The next line enables shell command completion for gcloud.
if [ -f "$HOME/projects/tf-gcp/google-cloud-sdk/completion.zsh.inc" ]; then . "$HOME/projects/tf-gcp/google-cloud-sdk/completion.zsh.inc"; fi

# Set up fzf key bindings and fuzzy completion
source <(fzf --zsh)

eval "$(zoxide init zsh)"

sshfresh() {
  ssh-keygen -R "[$1]:2148" 2>/dev/null
  ssh -p 2148 ops@"$1"
}

sshconf() {
  local infra="$HOME/ffy/infrastructure/environments"
  local conf="$HOME/.ssh/config.d/swarm.conf"
  mkdir -p "$HOME/.ssh/config.d"

  if [ ! -f "$HOME/.ssh/config" ] || ! grep -q 'Include config.d/\*' "$HOME/.ssh/config"; then
    printf 'Include config.d/*\n\n' | cat - "$HOME/.ssh/config" 2>/dev/null > "$HOME/.ssh/config.tmp" \
      && mv "$HOME/.ssh/config.tmp" "$HOME/.ssh/config" \
      || printf 'Include config.d/*\n' > "$HOME/.ssh/config"
  fi

  : > "$conf"
  for env in dev hal prod mgmt; do
    local dir="$infra/$env"
    [ -d "$dir" ] || continue
    local mgr_ip worker_ip
    mgr_ip=$(tofu -chdir="$dir" output -raw manager_ip 2>/dev/null)
    worker_ip=$(tofu -chdir="$dir" output -raw worker_ip 2>/dev/null)
    if [ -n "$mgr_ip" ] && [ "$mgr_ip" != "null" ]; then
      printf 'Host %sm\n    HostName %s\n    Port 2148\n    User ops\n\n' "$env" "$mgr_ip" >> "$conf"
    fi
    if [ -n "$worker_ip" ] && [ "$worker_ip" != "null" ]; then
      printf 'Host %sw\n    HostName %s\n    Port 2148\n    User ops\n\n' "$env" "$worker_ip" >> "$conf"
    fi
  done
  echo "Wrote $(grep -c '^Host ' "$conf") hosts to $conf"
}

export PATH="/opt/homebrew/opt/libpq/bin:$HOME/.local/bin:$PATH"
eval "$(direnv hook zsh)"
