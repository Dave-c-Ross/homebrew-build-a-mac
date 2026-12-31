# occ - pick an OpenShift cluster: sets KUBECONFIG in the current shell only.
# Looks for $OCC_KUBE_DIR/kubeconfig_<name>.yaml (default dir: ~/.kube).
# This must be a shell function, not a script: a child process cannot change
# the environment of the shell that started it.
#
# Cluster metadata (from the `clusters:` section of the build-a-mac config) is
# written by `build-a-mac apply` into these arrays, keyed by cluster name.
typeset -gA _OCC_SERVER _OCC_NS _OCC_PROD

_occ_names() {
  emulate -L zsh
  setopt null_glob
  local f n
  for f in "${OCC_KUBE_DIR:-$HOME/.kube}"/kubeconfig_*.yaml; do
    n=${f:t}
    n=${n#kubeconfig_}
    n=${n%.yaml}
    [[ -n $n ]] && print -r -- $n
  done
}

# Prompt segment: cluster name of the active KUBECONFIG, red + bold for prod.
# Use it in your own prompt as: $(occ_prompt_info)   (needs: setopt prompt_subst)
occ_prompt_info() {
  [[ -n ${KUBECONFIG-} ]] || return 0
  local n=${KUBECONFIG%%:*}
  n=${n:t}
  n=${n#kubeconfig_}
  n=${n%.yaml}
  if [[ -n ${_OCC_PROD[$n]-} ]]; then
    print -rn -- "%F{red}%B⎈ ${n//\%/%%}%b%f"
  else
    print -rn -- "%F{cyan}⎈ ${n//\%/%%}%f"
  fi
}

_occ_use() {
  emulate -L zsh
  local f=$1 mode ctx n
  [[ -f $f ]] || { print -u2 "occ: file not found: $f"; return 1; }
  mode=$(/usr/bin/stat -f %Lp "$f" 2>/dev/null)
  [[ $mode == (600|400) ]] || print -u2 "occ: warning: $f has mode ${mode:-?} (it holds credentials); run: chmod 600 \"$f\""
  if [[ -n ${KUBECONFIG-} && $KUBECONFIG != $f ]]; then
    typeset -g _OCC_PREV=$KUBECONFIG
  fi
  export KUBECONFIG=$f
  print -r -- "KUBECONFIG=$f"
  n=${f:t}
  n=${n#kubeconfig_}
  n=${n%.yaml}
  [[ -n ${_OCC_PROD[$n]-} ]] && print -u2 "occ: WARNING: '$n' is a PRODUCTION cluster"
  if (( $+commands[oc] )); then
    ctx=$(oc config current-context 2>/dev/null)
  elif (( $+commands[kubectl] )); then
    ctx=$(kubectl config current-context 2>/dev/null)
  fi
  [[ -n $ctx ]] && print -r -- "context: $ctx"
  return 0
}

# occ login [name [oc login args...]]
# Creates/refreshes kubeconfig_<name>.yaml using the server set under `clusters:`.
_occ_login() {
  emulate -L zsh
  local dir="${OCC_KUBE_DIR:-$HOME/.kube}" name=${1-} f k server
  local -a args
  if [[ -z $name ]]; then
    if (( ! $#_OCC_SERVER )); then
      print -u2 "occ: no clusters defined; add a 'clusters:' section to your build-a-mac config and run: build-a-mac apply"
      return 1
    fi
    for k in ${(ko)_OCC_SERVER}; do
      if [[ -f $dir/kubeconfig_$k.yaml ]]; then print -r -- "  $k  ($_OCC_SERVER[$k])"
      else print -r -- "  $k  ($_OCC_SERVER[$k])  [no kubeconfig yet]"; fi
    done
    return 0
  fi
  shift
  [[ $name =~ '^[A-Za-z0-9_][A-Za-z0-9_.-]*$' ]] || { print -u2 "occ: invalid cluster name"; return 1; }
  server=${_OCC_SERVER[$name]-}
  [[ -n $server ]] || { print -u2 "occ: '$name' has no server in 'clusters:' (see: occ login)"; return 1; }
  (( $+commands[oc] )) || { print -u2 "occ: oc not found in PATH"; return 1; }
  args=("$@")
  (( $#args )) || args=(--web)
  f="$dir/kubeconfig_$name.yaml"
  mkdir -p "$dir" || return 1
  # umask 077: the new kubeconfig is created readable by you only
  ( umask 077; KUBECONFIG=$f oc login --server="$server" "${args[@]}" ) || return 1
  [[ -n ${_OCC_NS[$name]-} ]] && { KUBECONFIG=$f oc project "$_OCC_NS[$name]" >/dev/null || print -u2 "occ: could not select project '$_OCC_NS[$name]'"; }
  _occ_use "$f"
}

# Draws the menu rows. Uses `names`, `files` (from occ) and `cur`, `w` (from
# _occ_menu) through zsh's dynamic scoping.
_occ_menu_draw() {
  local i badge pad
  local R=$'\e[0m' B=$'\e[1m' C=$'\e[36m' G=$'\e[32m' RD=$'\e[31m'
  for i in {1..$#names}; do
    badge=""
    [[ ${KUBECONFIG%%:*} == "$files[i]" ]] && badge+="  ${G}● active${R}"
    [[ -n ${_OCC_PROD[$names[i]]-} ]] && badge+="  ${B}${RD}⚠ PROD${R}"
    pad=${(r:$w:)names[i]}
    if (( i == cur )); then
      print -r -- $'\e[2K'"${B}${C}  ❯ ${pad}${R}${badge}"
    else
      print -r -- $'\e[2K'"     ${pad}${badge}"
    fi
  done
}

# Interactive arrow-key menu. Reads `names` and `files` from occ (dynamic scope),
# sets REPLY to the chosen index; returns 1 if cancelled.
_occ_menu() {
  emulate -L zsh
  local n=$#names cur=1 w=0 i key k2 k3
  local R=$'\e[0m' B=$'\e[1m' D=$'\e[2m' C=$'\e[36m'
  local bar=${(l:30::─:)}
  for i in {1..$n}; do
    (( ${#names[i]} > w )) && w=${#names[i]}
    [[ ${KUBECONFIG%%:*} == "$files[i]" ]] && cur=$i
  done

  print
  print -r -- "  ${C}╭${bar}╮${R}"
  print -r -- "  ${C}│${R}  ${B}OCC OpenShift Clusters CLI${R}  ${C}│${R}"
  print -r -- "  ${C}╰${bar}╯${R}"
  print -r -- "  ${D}↑/↓ move · enter select · 1-9 jump · q quit${R}"
  print
  {
    print -n $'\e[?25l'
    _occ_menu_draw
    while true; do
      read -rsk1 key || return 1
      case $key in
        $'\e')
          read -rsk1 -t 0.05 k2 || return 1            # lone Esc: cancel
          if [[ $k2 == '[' || $k2 == 'O' ]]; then
            read -rsk1 -t 0.05 k3
            while [[ $k3 == [0-9\;] ]]; do read -rsk1 -t 0.05 k3 || break; done
            case $k3 in
              A) (( cur = cur > 1 ? cur - 1 : n )) ;;
              B) (( cur = cur < n ? cur + 1 : 1 )) ;;
            esac
          fi ;;
        k) (( cur = cur > 1 ? cur - 1 : n )) ;;
        j) (( cur = cur < n ? cur + 1 : 1 )) ;;
        [1-9]) (( key <= n )) && cur=$key ;;
        $'\n'|$'\r') REPLY=$cur; return 0 ;;
        q|Q|$'\x03') return 1 ;;
      esac
      print -n "\e[${n}A"
      _occ_menu_draw
    done
  } always {
    # restore the cursor and erase the menu (blank + 3 box + hint + blank + rows)
    print -n $'\e[?25h'"\e[$((n + 6))A"$'\e[J'
  }
}

occ() {
  emulate -L zsh
  setopt null_glob
  local dir="${OCC_KUBE_DIR:-$HOME/.kube}"
  local -a names files hits
  local f n i target choice mark
  for f in "$dir"/kubeconfig_*.yaml; do
    n=${f:t}
    n=${n#kubeconfig_}
    n=${n%.yaml}
    [[ -n $n ]] || continue
    names+=($n)
    files+=($f)
  done

  case "${1-}" in
    -h|--help)
      print -r -- "usage: occ [name]    pick a cluster (menu if no name; unique prefix is enough)"
      print -r -- "       occ -l        list clusters (* = active)"
      print -r -- "       occ -         switch back to the previous cluster"
      print -r -- "       occ -c        show the active KUBECONFIG"
      print -r -- "       occ -u        unset KUBECONFIG"
      print -r -- "       occ login [name [oc login args]]"
      print -r -- "                     create/refresh a kubeconfig from the 'clusters:' config"
      print -r -- "clusters: $dir/kubeconfig_<name>.yaml   (override dir with OCC_KUBE_DIR)"
      return 0 ;;
    -c|--current)
      if [[ -n ${KUBECONFIG-} ]]; then print -r -- "KUBECONFIG=$KUBECONFIG"; else print "KUBECONFIG is not set"; fi
      return 0 ;;
    -u|--unset)
      unset KUBECONFIG
      print "KUBECONFIG unset"
      return 0 ;;
    -)
      [[ -n ${_OCC_PREV-} ]] || { print -u2 "occ: no previous cluster"; return 1; }
      _occ_use "$_OCC_PREV"
      return ;;
    login)
      shift
      _occ_login "$@"
      return ;;
  esac

  if (( ! $#names )); then
    print -u2 "occ: no kubeconfig found matching $dir/kubeconfig_*.yaml (try: occ login)"
    return 1
  fi

  case "${1-}" in
    -l|--list)
      for i in {1..$#names}; do
        mark=" "; [[ ${KUBECONFIG-} == "$files[i]" ]] && mark="*"
        print -r -- "$mark $names[i]"
      done
      return 0 ;;
    -*)
      print -u2 "occ: unknown option: $1 (see occ --help)"
      return 1 ;;
  esac

  if [[ -n ${1-} ]]; then
    for i in {1..$#names}; do
      [[ $names[i] == "$1" ]] && { target=$i; break; }
    done
    if [[ -z $target ]]; then
      for i in {1..$#names}; do
        [[ $names[i] == "$1"* ]] && hits+=($i)
      done
      (( $#hits == 1 )) && target=$hits[1]
    fi
    [[ -n $target ]] || { print -u2 "occ: no unique cluster matching '$1' (try: occ -l)"; return 1; }
  elif [[ -t 0 && -t 1 ]]; then
    _occ_menu || return 1
    target=$REPLY
  else
    for i in {1..$#names}; do
      mark=" "; [[ ${KUBECONFIG-} == "$files[i]" ]] && mark="*"
      print -r -- "$mark $i) $names[i]"
    done
    read -r "choice?Select cluster [1-$#names]: " || return 1
    [[ $choice == <-> ]] && (( choice >= 1 && choice <= $#names )) || { print -u2 "occ: invalid selection"; return 1; }
    target=$choice
  fi

  _occ_use "$files[target]"
}

_occ_complete() {
  local -a names
  if [[ ${words[2]-} == login ]]; then
    names=(${(ko)_OCC_SERVER})
  else
    names=(${(f)"$(_occ_names)"} login)
  fi
  _describe 'cluster' names
}
(( $+functions[compdef] )) && compdef _occ_complete occ

# Show the active cluster in the right prompt (disable with `occ: {prompt: false}`).
# Done on the first prompt because oh-my-zsh loads the theme after this file.
if [[ ${_OCC_PROMPT-1} == 1 ]]; then
  setopt prompt_subst
  autoload -Uz add-zsh-hook
  _occ_inject_prompt() {
    [[ $RPROMPT == *occ_prompt_info* ]] || RPROMPT='$(occ_prompt_info)'"${RPROMPT:+ $RPROMPT}"
    add-zsh-hook -d precmd _occ_inject_prompt
  }
  add-zsh-hook precmd _occ_inject_prompt
fi
