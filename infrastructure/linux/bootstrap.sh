#!/usr/bin/env bash
set -Eeuo pipefail
trap 'printf "[bootstrap] Falha na linha %s (status %s).\n" "$LINENO" "$?" >&2' ERR

if (( EUID != 0 )); then
  printf '[bootstrap] Execute este script como root.\n' >&2
  exit 1
fi

packages=(
  curl wget git vim jq unzip ca-certificates iproute2 iputils-ping
  dnsutils net-tools tcpdump traceroute htop sysstat
)
missing=()
for package in "${packages[@]}"; do
  if [[ "$(dpkg-query -W -f='${Status}' "$package" 2>/dev/null)" != 'install ok installed' ]]; then
    missing+=("$package")
  fi
done
if (( ${#missing[@]} )); then
  export DEBIAN_FRONTEND=noninteractive
  apt-get -o DPkg::Lock::Timeout=120 -o Acquire::Retries=3 -o APT::Update::Error-Mode=any update
  apt-get -o DPkg::Lock::Timeout=120 -o Acquire::Retries=3 install -y --no-install-recommends "${missing[@]}"
fi

if [[ "$(timedatectl show --property=Timezone --value)" != 'America/Sao_Paulo' ]]; then
  timedatectl set-timezone America/Sao_Paulo
fi

ssh_config=/etc/ssh/sshd_config.d/00-cognite-lab.conf
ssh_options=$'PasswordAuthentication no\nKbdInteractiveAuthentication no'
if [[ ! -f "$ssh_config" || "$(cat "$ssh_config")" != "$ssh_options" ]]; then
  printf '%s\n' "$ssh_options" > "$ssh_config"
fi
effective_ssh_config=$(/usr/sbin/sshd -T)
if ! grep -Fqx 'passwordauthentication no' <<< "$effective_ssh_config" ||
   ! grep -Fqx 'kbdinteractiveauthentication no' <<< "$effective_ssh_config"; then
  printf '[bootstrap] A configuracao efetiva do SSH ainda permite autenticacao por senha.\n' >&2
  exit 1
fi
systemctl enable --now ssh.service
systemctl reload ssh.service

if [[ -n "${LAB_SSH_KEY_BASE64:-}" ]]; then
  key=$(printf '%s' "$LAB_SSH_KEY_BASE64" | base64 --decode)
  printf '%s\n' "$key" | ssh-keygen -l -f - >/dev/null
  IFS=: read -r username _ _ _ _ home _ < <(getent passwd vagrant)
  ssh_dir="$home/.ssh"
  authorized_keys="$ssh_dir/authorized_keys"

  # Escreve com os privilegios da conta de destino, inclusive em caso de symlink.
  runuser -u "$username" -- mkdir -p "$ssh_dir"
  runuser -u "$username" -- chmod 0700 "$ssh_dir"
  runuser -u "$username" -- bash -eu -c '
    umask 077
    touch "$1"
    chmod 0600 "$1"
    if ! grep -Fqx -- "$2" "$1"; then
      # Preserva chaves existentes, inclusive se a ultima linha nao tem newline.
      printf "\n%s\n" "$2" >> "$1"
    fi
  ' bash "$authorized_keys" "$key"
fi

printf '[bootstrap] %s pronto para acesso SSH (%s).\n' "$(hostname)" "$(timedatectl show --property=Timezone --value)"
