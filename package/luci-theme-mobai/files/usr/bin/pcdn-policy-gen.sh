#!/bin/sh
# pcdn-policy engine (device manager): per-device time-window reject + CS1 demotion + optional upload cap
# tables:
#   inet n1_block  : per-device time-window reject, BOTH directions (catches established + inbound probes)
#   inet pcdn_mark : always-on cs1 demotion, honored by cake qdisc
GEN=/etc/pcdn_policy.nft
CMD=uci

norm_mac() {
	mac=$(echo "$1" | awk '{print tolower($0)}')
	case "$mac" in
	  ??-??-??-??-??-??) mac=$(echo "$mac" | sed 's/-/:/g') ;;
	esac
	echo "$mac"
}
valid_mac() {
	case "$1" in
	  ??:??:??:??:??:??) return 0 ;;
	  *) return 1 ;;
	esac
}
dev_on() {
	[ "$($CMD -q get pcdn-policy.@device[$1].enabled)" = "0" ] && return 1
	return 0
}

gen_nft() {
	ENABLED=$($CMD -q get pcdn-policy.settings.enabled) || ENABLED=1
	{
	echo "table inet n1_block {"
	echo "	chain ctr {"
	echo "		type filter hook forward priority -20; policy accept;"
	if [ "$ENABLED" = "1" ]; then
		i=0
		while $CMD -q get pcdn-policy.@device[$i] >/dev/null 2>&1; do
			start=$($CMD -q get pcdn-policy.@device[$i].start)
			stop=$($CMD -q get pcdn-policy.@device[$i].stop)
			mac=$(norm_mac "$($CMD -q get pcdn-policy.@device[$i].mac)")
			if dev_on $i && valid_mac "$mac"; then
				if [ "$start" = "$stop" ]; then
					# start==stop (incl. both empty) -> block all day, both directions
					echo "		ether saddr $mac counter reject"
					echo "		ether daddr $mac counter reject"
				elif [ -n "$start" ] && [ -n "$stop" ]; then
					# start/stop = blocked window; allowed window is stop -> start
					echo "		meta hour != \"$stop\"-\"$start\" ether saddr $mac counter reject"
					echo "		meta hour != \"$stop\"-\"$start\" ether daddr $mac counter reject"
				else
					echo "		ether saddr $mac counter reject"
					echo "		ether daddr $mac counter reject"
				fi
			fi
			i=$((i+1))
		done
	fi
	echo "	}"
	echo "}"
	echo "table inet pcdn_mark {"
	echo "	chain m {"
	echo "		type filter hook forward priority mangle; policy accept;"
	i=0
	while $CMD -q get pcdn-policy.@device[$i] >/dev/null 2>&1; do
		if dev_on $i; then
			mac=$(norm_mac "$($CMD -q get pcdn-policy.@device[$i].mac)")
			rl=$($CMD -q get pcdn-policy.@device[$i].ratelimit)
			if valid_mac "$mac"; then
				# per-device upload cap first (drops excess, TCP backs off), then demote the rest
				if [ -n "$rl" ] && [ "$rl" != "0" ]; then
					echo "		oifname \"pppoe-wan\" ether saddr $mac limit rate over $rl kbytes/second burst 128 kbytes counter drop"
				fi
				if [ "$($CMD -q get pcdn-policy.@device[$i].demote)" = "1" ]; then
					echo "		oifname \"pppoe-wan\" ether saddr $mac ip dscp set cs1 counter"
					echo "		oifname \"pppoe-wan\" ether saddr $mac ip6 dscp set cs1 counter"
				fi
			fi
		fi
		i=$((i+1))
	done
	echo "	}"
	echo "}"
	} > "$GEN"
}

gen_nft

nft delete table inet n1_block 2>/dev/null
nft delete table inet pcdn_mark 2>/dev/null
nft -f "$GEN" && echo "pcdn-policy: ruleset loaded ($GEN)"
