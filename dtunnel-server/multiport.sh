#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
plugin=/usr/share/netfilter-persistent/plugins.d/90-dtunnel-multiport
iface_file=/etc/dtunnel-multiport.interface
ports=80,81,443,2053,2083,2087,2096,8080,8081,8443,8888

# netfilter-persistent calls every plugin on save/flush/stop as well.
case ${1:-install} in
  save|flush|stop) exit 0 ;;
  install)
    [[ $EUID == 0 ]] || { echo "Execute como root." >&2; exit 1; }
    if grep -iq '^ENABLED=yes$' /etc/ufw/ufw.conf 2>/dev/null; then
      echo "UFW ativo. Gerencie as portas pelo UFW." >&2
      exit 1
    fi
    iface=$(ip -4 route show default | awk 'NR == 1 {for(i=1;i<NF;i++) if($i=="dev") print $(i+1)}')
    [[ $iface =~ ^[a-zA-Z0-9_.:-]{1,15}$ ]] || { echo "Interface IPv4 padrão ausente." >&2; exit 1; }
    if ! command -v netfilter-persistent >/dev/null || ! command -v iptables >/dev/null; then
      apt-get update -qq
      DEBIAN_FRONTEND=noninteractive apt-get install -y --no-remove --no-install-recommends iptables netfilter-persistent
    fi
    if [[ -f $iface_file && $(cat "$iface_file") != "$iface" && -x $plugin ]]; then "$plugin" remove; fi
    printf '%s\n' "$iface" > "$iface_file"
    install -D -m 755 "$0" "$plugin"
    systemctl enable netfilter-persistent.service
    "$plugin" start
    echo "Multiport TCP ativo em $iface: $ports"
    ;;
  start|restart|reload|force-reload|remove)
    [[ -f $iface_file ]] || exit 0
    iface=$(cat "$iface_file")
    rule=(-i "$iface" -p tcp -m multiport --dports "$ports" -m comment --comment dtunnel-multiport -j ACCEPT)
    if [[ $1 == remove ]]; then
      while iptables -w -C INPUT "${rule[@]}" 2>/dev/null; do iptables -w -D INPUT "${rule[@]}"; done
      exit 0
    fi
    if grep -iq '^ENABLED=yes$' /etc/ufw/ufw.conf 2>/dev/null; then exit 0; fi
    # Preserve earlier targeted rules. Insert ahead of a catch-all DROP or REJECT.
    rules=$(iptables -w -S INPUT)
    position=$(awk '/^-A INPUT / {n++} /^-A INPUT -j (DROP|REJECT)( |$)/ {print n; exit}' <<< "$rules")
    if iptables -w -C INPUT "${rule[@]}" 2>/dev/null; then
      existing=$(awk '/^-A INPUT / {n++} /--comment "?dtunnel-multiport"? -j ACCEPT/ {print n; exit}' <<< "$rules")
      if [[ -z $position || ( -n $existing && $existing -lt $position ) ]]; then exit 0; fi
      iptables -w -D INPUT "${rule[@]}"
    fi
    if [[ -n $position ]]; then iptables -w -I INPUT "$position" "${rule[@]}"
    else iptables -w -A INPUT "${rule[@]}"; fi
    ;;
  uninstall)
    if [[ -x $plugin ]]; then "$plugin" remove; fi
    # A manual netfilter-persistent save may also have serialized our live rule.
    if [[ -f /etc/iptables/rules.v4 ]]; then
      sed -i -E '/^-A INPUT .*--comment "?dtunnel-multiport"? -j ACCEPT$/d' /etc/iptables/rules.v4
    fi
    rm -f "$plugin" "$iface_file"
    ;;
  *) echo "Ação desconhecida: $1" >&2; exit 1 ;;
esac
