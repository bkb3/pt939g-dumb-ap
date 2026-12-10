#!/bin/sh
BB=/usr/osgi/mybin/bb
TC=/userfs/bin/tcapi
GW=192.168.1.1
DNS=192.168.1.1

if [ ! -s /etc/shadow ]; then
    cp /etc/passwd /etc/shadow
    chmod 600 /etc/shadow
fi

cat << 'PROFILE' > /etc/profile
export PATH=/usr/osgi/mybin:/usr/osgi/mybin/ssh:/userfs/bin:/usr/sbin:/bin:/usr/bin:/sbin:/usr/osgi/mybin/bb

case $- in
    *i*)
        if [ -z "$MY_ASH_DONE" ] && [ -x /usr/osgi/mybin/bb/ash ]; then
            export MY_ASH_DONE=1
            export SHELL=/usr/osgi/mybin/bb/ash
            exec /usr/osgi/mybin/bb/ash -l
        fi
        ;;
esac
PROFILE

if [ -s /usr/osgi/mybin/tz.conf ]; then
    cat /usr/osgi/mybin/tz.conf > /etc/TZ
else
    echo "NPT-5:45" > /etc/TZ
fi

"$BB/pidof" sshd >/dev/null || /usr/osgi/mybin/ssh/sshd -f /usr/osgi/mybin/ssh/sshd_config
"$BB/pidof" httpd >/dev/null || "$BB/httpd" -p 8081 -h /usr/osgi/mybin/www

sync_vaps() {
    band_pfx="$1"
    if_pfx="$2"
    for n in 1 2 3; do
        en=$("$TC" get "${band_pfx}_Entry${n}" EnableSSID 2>/dev/null | "$BB/sed" 's/[^0-9]//g')
        if [ "$en" = "1" ]; then
            ifconfig "${if_pfx}${n}" up 2>/dev/null
            brctl addif br0 "${if_pfx}${n}" 2>/dev/null
        else
            brctl delif br0 "${if_pfx}${n}" 2>/dev/null
            ifconfig "${if_pfx}${n}" down 2>/dev/null
        fi
    done
}

net_settle() {
    # Wait up to 30s for br0 IP using POSIX for-loop (no $((...)) needed)
    for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30; do
        if "$BB/ifconfig" br0 2>/dev/null | "$BB/grep" -q 'inet addr:'; then
            break
        fi
        "$BB/sleep" 1
    done

    # Wait for cfg_manager to finish its post-boot network reset
    "$BB/sleep" 20

    for pass in 1 2; do
        for j in 1 2 3 4 5; do
            "$BB/route" del default 2>/dev/null || break
        done
        "$BB/route" add default gw "$GW" dev br0 2>/dev/null
        echo "nameserver $DNS" > /etc/resolv.conf
        sync_vaps "WLan11ac" "rai"
        sync_vaps "WLan" "ra"
        [ "$pass" = "1" ] && "$BB/sleep" 15
    done
}


net_settle &
