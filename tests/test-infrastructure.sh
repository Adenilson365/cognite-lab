#!/usr/bin/env bash
set -uo pipefail

if ! cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."; then
  printf 'FAIL caminho do projeto\n' >&2
  exit 1
fi

failures=0
check() {
  local label=$1
  shift
  if "$@"; then
    printf 'PASS %s\n' "$label"
  else
    printf 'FAIL %s\n' "$label" >&2
    failures=$((failures + 1))
  fi
}

trim() {
  local value=$1
  value="${value#"${value%%[![:space:]]*}"}"
  printf '%s' "${value%"${value##*[![:space:]]}"}"
}

host_ping() {
  case "$OSTYPE" in
    msys*|cygwin*) ping -n 1 -w 2000 "$1" | grep -i 'ttl=' >/dev/null ;;
    *) ping -c 1 "$1" >/dev/null ;;
  esac
}

linux_checks() {
  local name=$1 ip=$2 cpu=$3 ram=$4 prefix=$5 names=$6
  local package peer_name peer_ip
  local failures=0
  local -a packages=(
    curl wget git vim jq unzip ca-certificates iproute2 iputils-ping
    dnsutils net-tools tcpdump traceroute htop sysstat
  )

  check "$name Ubuntu 24.04" bash -c '. /etc/os-release; [[ $ID == ubuntu && $VERSION_ID == 24.04 ]]'
  check "$name hostname" test "$(hostname)" = "$name"
  check "$name timezone" test "$(timedatectl show --property=Timezone --value)" = 'America/Sao_Paulo'
  check "$name IPv4 $ip/24" bash -o pipefail -c '
    ip -o -4 address show to "$1/32" | awk -v want="$1/24" "\$4 == want { found=1 } END { exit !found }"
  ' bash "$ip"
  check "$name rota NAT" bash -o pipefail -c '
    ip -4 route show default | awk "\$3 == \"10.0.2.2\" { found=1 } END { exit !found }"
  '
  check "$name vCPU ($cpu)" test "$(getconf _NPROCESSORS_ONLN)" -eq "$cpu"
  check "$name RAM (configurada em ${ram} MiB)" awk -v expected="$ram" '
    $1 == "MemTotal:" { found = ($2 >= expected * 1024 * 0.9 && $2 <= expected * 1024) }
    END { exit !found }
  ' /proc/meminfo

  for package in "${packages[@]}"; do
    check "$name pacote $package" test "$(dpkg-query -W -f='${Status}' "$package" 2>/dev/null)" = 'install ok installed'
  done

  for peer_name in opc-server cognite-extractor monitoring; do
    [[ "$peer_name" != "$name" ]] || continue
    case "$peer_name" in
      opc-server) peer_ip="$prefix.10" ;;
      cognite-extractor) peer_ip="$prefix.20" ;;
      monitoring) peer_ip="$prefix.30" ;;
    esac
    check "$name -> $peer_name ($peer_ip)" bash -c 'ping -c 1 -W 2 "$1" >/dev/null' bash "$peer_ip"
    if [[ "$names" == true ]]; then
      check "$name resolve $peer_name -> $peer_ip" bash -o pipefail -c '
        getent ahostsv4 "$1" | awk -v want="$2" "\$1 == want { found=1 } END { exit !found }"
      ' bash "$peer_name" "$peer_ip"
    fi
  done

  (( failures == 0 ))
}

check 'configuracao do Vagrant' vagrant validate --ignore-provider
(( failures == 0 )) || exit 1

prefix=$(trim "${LAB_NETWORK:-}")
prefix=${prefix:-192.168.56}
names=$(trim "${LAB_TEST_NAMES:-}")
names=${names:-false}
if [[ "$names" != true && "$names" != false ]]; then
  printf 'FAIL LAB_TEST_NAMES aceita true ou false.\n' >&2
  exit 1
fi

check "host -> opc-server ($prefix.10)" host_ping "$prefix.10"
check "host -> cognite-extractor ($prefix.20)" host_ping "$prefix.20"
check "host -> monitoring ($prefix.30)" host_ping "$prefix.30"

linux_functions=$(declare -f check linux_checks)
for name in opc-server monitoring; do
  case "$name" in
    opc-server)
      ip="$prefix.10"
      cpu=$(trim "${LAB_OPC_CPU:-}")
      ram=$(trim "${LAB_OPC_MEMORY:-}")
      ram=${ram:-2048} ;;
    monitoring)
      ip="$prefix.30"
      cpu=$(trim "${LAB_MONITORING_CPU:-}")
      ram=$(trim "${LAB_MONITORING_MEMORY:-}")
      ram=${ram:-4096} ;;
  esac
  printf -v invocation '\nlinux_checks %q %q %q %q %q %q' "$name" "$ip" "${cpu:-2}" "$ram" "$prefix" "$names"
  printf -v remote 'bash -c %q' "${linux_functions}${invocation}"
  if vagrant ssh "$name" -c 'exit 0'; then
    printf 'PASS acesso SSH em %s\n' "$name"
    check "$name verificacoes no guest" vagrant ssh "$name" -c "$remote"
  else
    check "acesso SSH em $name" false
  fi
done

if [[ -z "$(trim "${LAB_WINDOWS_PASSWORD:-}")" ]]; then
  printf 'FAIL acesso WinRM: exporte LAB_WINDOWS_PASSWORD.\n' >&2
  failures=$((failures + 1))
elif vagrant winrm cognite-extractor -c 'exit 0'; then
  printf 'PASS acesso WinRM em cognite-extractor\n'
  cpu=$(trim "${LAB_EXTRACTOR_CPU:-}")
  ram=$(trim "${LAB_EXTRACTOR_MEMORY:-}")
  printf -v remote '& {\n%s\n} -Network %s -ExpectedCpu %s -ExpectedMemoryMiB %s' \
    "$(< tests/Test-Infrastructure.ps1)" "'$prefix'" "${cpu:-2}" "${ram:-4096}"
  [[ "$names" == false ]] || remote+=' -CheckNames'
  check 'cognite-extractor verificacoes no guest' vagrant winrm cognite-extractor -c "$remote"
else
  check 'acesso WinRM em cognite-extractor' false
fi

if (( failures > 0 )); then
  printf 'FAIL infraestrutura (%s verificacoes ou grupos com falha)\n' "$failures" >&2
  exit 1
fi
printf 'PASS infraestrutura\n'
