#!/bin/bash
# Does joining work through home routers? Builds a small internet out of network
# namespaces, which need no rights and touch nothing real, and plays through it.
# Usage: tests/nat.sh [case...]      Needs nft, ip, unshare and python.
cd "$(dirname "$0")/.." || exit 1
cases="knock upnp cgnat same list shifty closed version"
if [ -z "$NAT_CASE" ]; then
	out=$(mktemp -d)
	for c in ${@:-$cases}; do
		mkdir "$out/$c"
		NAT_CASE=$c NAT_OUT="$out/$c" unshare -Urnm --kill-child --pid --fork "$0" >"$out/$c/log" 2>&1 &
	done
	wait
	bad=0
	for c in ${@:-$cases}; do
		echo "== $c"
		grep -hE '^(PASS|FAIL|WAY|MAPPED|UNMAPPED)|SCRIPT ERROR' -A1 "$out/$c"/{log,host.log,guest.log} 2>/dev/null | grep -E '^(PASS|FAIL|WAY|MAPPED|UNMAPPED)|ERROR|at:'
		grep -qhE '^FAIL|SCRIPT ERROR' "$out/$c"/*log && bad=1
		grep -qh '^PASS' "$out/$c"/*log 2>/dev/null || bad=1
	done
	[ $bad = 0 ] && echo "ALL PASSED" || { echo "SOMETHING FAILED (logs in $out)"; exit 1; }
	exit
fi
set -e
# 44.44.44.x is a stand-in: the ranges meant for examples do not count as internet
mount -t proc proc /proc
mount -t tmpfs t /run
export XDG_DATA_HOME=$NAT_OUT/data XDG_CONFIG_HOME=$NAT_OUT/data
for n in net rh rg h g; do ip netns add $n; ip -n $n link set lo up; done
ip -n net link add name br type bridge; ip -n net link set dev br up
ip -n net addr add 44.44.44.2/24 dev br; ip -n net addr add 44.44.44.3/24 dev br
# A router: name, its address outside, extra words for masquerade
router() {
	ip link add name wan netns "$1" type veth peer name "w$1" netns net
	ip -n net link set dev "w$1" master br up
	ip -n "$1" addr add "$2/24" dev wan; ip -n "$1" link set wan up
	ip -n "$1" link add name lan type bridge; ip -n "$1" addr add 192.168.1.1/24 dev lan; ip -n "$1" link set lan up
	ip netns exec "$1" sh -c "echo 1 > /proc/sys/net/ipv4/ip_forward" 
	ip netns exec "$1" nft -f - <<-N
		table ip nat {
			chain pre { type nat hook prerouting priority -100; }
			chain post { type nat hook postrouting priority 100; oifname "wan" masquerade $3; }
		}
		table ip f {
			chain across { type filter hook forward priority 0; policy drop; ct state established,related accept; iifname "lan" accept; ct status dnat accept; }
			chain inward { type filter hook input priority 0; policy drop; ct state established,related accept; iifname { "lan", "lo" } accept; }
		}
	N
}
# A computer behind it: name, router, address
computer() {
	ip link add name eth netns "$1" type veth peer name "l$1" netns "$2"
	ip -n "$2" link set dev "l$1" master lan up
	ip -n "$1" addr add "$3/24" brd + dev eth; ip -n "$1" link set eth up; ip -n "$1" route add default via 192.168.1.1
}
c=$NAT_CASE
case $c in shifty) hers="random" ;; closed) his="random" ;; esac # a new port for everybody they talk to
router rh 44.44.44.10 $hers
router rg 44.44.44.20 $his
computer h rh 192.168.1.50
case $c in same|list|version) computer g rh 192.168.1.60 ;; *) computer g rg 192.168.1.50 ;; esac
ip netns exec net python3 -I tests/nat_helpers.py stun 44.44.44.2 &
ip netns exec net python3 -I tests/nat_helpers.py stun 44.44.44.3 &
case $c in
	upnp) ip netns exec rh python3 -I tests/nat_helpers.py router 192.168.1.1 44.44.44.10 & ;;
	cgnat) ip netns exec rh python3 -I tests/nat_helpers.py router 192.168.1.1 100.64.3.4 & ;; # opens a port, but not one on the internet
esac
sleep 0.7
case $c in knock|cgnat) how=answer ;; upnp|same) how=code ;; shifty) how=shut ;; *) how=$c ;; esac
play() { ip netns exec "$1" timeout 80 godot --headless --path . res://tests/reach.tscn -- "$2" "$NAT_OUT" $how >"$NAT_OUT/$2.log" 2>&1; }
play h host & a=$!
if [ $c != shifty ]; then play g guest & b=$!; wait $b || true; fi
wait $a || true
sleep 0.5
case $c in
	upnp) w="WAY OPEN" ;; knock|cgnat) w="WAY KNOCK" ;; shifty) w="WAY SHUT" ;; *) w="WAY KNOCK" ;;
esac
grep -q "^$w" "$NAT_OUT/host.log" && echo "PASS  the host knows how it can be reached ($w)" || echo "FAIL  expected $w"
