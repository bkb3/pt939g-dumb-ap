# Youhua PT939G (EcoNet EN751221) — SSH & Lightweight Web UI

Turns a CMCC-branded **YHTC PT939G** (`HW V1.0`, `Region=FJ`, `V1.0.03`, Linux `2.6.36` big-endian `mips`) into a manageable dumb AP with persistence on the writable UBIFS partition at `/usr/osgi`. Read the backstory at the [end](#story).

## What This Adds


- Exposes all **4 MBSSID slots per band** (`rai0..3` on 5 GHz MT7612E, `ra0..3` on 2.4 GHz MT7592) instead of stock Boa's `WebSsidNum` limit (`1` / `2`).
- LED status and toggle right on the summary page.
- Hardware/firmware summary (`Model`, `CPU`, `Kernel`, `Firmware`), switch link status, optional Pi-hole v6 stats, on-demand `iwpriv rai0 stat` (`stat5`), `dmesg` tail, `ping`, stock Boa toggle + password editor (`CMCCAdmin` kept read-only), and `.tar.gz` backup.
- Single-dropdown per-AP editor (`SSID`, `AuthMode`, password, `Enabled`, `Hidden`, `Isolated`, `WMM`, `MaxStaNum`) that does not overwrite inputs during refreshes.
- Terminal UI in browser to run basic shell commands.
- Persistent OpenSSH and BusyBox `httpd` on port `8081` launched from `/usr/osgi/remote_ctl/remote_ctrl_client`.
- Light/dark theme toggle (light default, saved in `localStorage`).
- LuCI-inspired layout (top nav, status cards, Apply workflow).




| Overview | 5G |
| :---: | :---: |
| <img src="overview.png" width="360" height="220" alt="Overview"> | <img src="5g.png" width="360" height="220" alt="5G"> |
| **2.4G** | **System** |
| <img src="2_4g.png" width="360" height="220" alt="2.4G"> | <img src="system.png" width="360" height="220" alt="System"> |

## Repo Layout

```text
.
├── README.md
├── pack.sh
├── pt939g.webp
├── overview.png
├── 5g.png
├── 2_4g.png
├── system.png
├── fetch.png # terminal fetch screenshot
└── overlay/
    └── usr/osgi/
        ├── remote_ctl/
        │   └── remote_ctrl_client   # boot wrapper -> start.sh &
        └── mybin/
            ├── tz.conf
            ├── ssh/                 # start.sh, sshd_config (bring your own sshd + host keys)
            └── www/                 # index.html + cgi-bin/{api,ctrl}
```


## Prerequisites

- Initial shell access (log in to the web UI first, then visit `http://192.168.1.1/cgi-bin/abcdidfope94e0934jiewru8ew414.cgi`).
- Confirm `/usr/osgi` is mounted `rw` (`mount`).
- Big-endian `mips` static binaries (not `mipsel`):
  - [BusyBox 1.26.2 `busybox-mips`](https://busybox.net/downloads/binaries/1.26.2-defconfig-multiarch/busybox-mips) (matches the `2.6.36` kernel well; newer builds can break on missing syscalls).
- Static OpenSSH `sshd` + `ssh-keygen` (optional `scp` / `sftp-server`), e.g. from [darkerego/mips-binaries](https://github.com/darkerego/mips-binaries/tree/master/openssh "darkerego/mips-binaries openssh folder"), plus generated host keys (generate them on your PC, no on-router `ssh-keygen` needed).


## Install

The summary step is compressing `overlay` dir, transferring this and busybox, ssh binaries to the router then copying these files in `/usr/osgi/mybin/` dir.

### 1. Pack `overlay/` on your PC

This will compress the overlay dir so you can copy everything instead of copying each file manually. We will decompress this later in the router. The python server hosts this locally so we can wget this compressed file.

Strip macOS metadata before serving (or run `./pack.sh` ):

```sh
COPYFILE_DISABLE=1 tar --exclude='.DS_Store' --exclude='._*' -czf overlay.tar.gz -C overlay usr
python3 -m http.server 8000
```



### 2. Stage `busybox-mips` and build `/usr/osgi/mybin/bb`

Avoid `/tmp` for large files—`/tmp` is uncapped `ramfs`:

```sh
mkdir -p /usr/osgi/mybin/ssh /usr/osgi/mybin/www/cgi-bin /usr/osgi/remote_ctl
wget http://<PC_IP>:8000/busybox-mips -O /usr/osgi/mybin/busybox.new
chmod +x /usr/osgi/mybin/busybox.new
/usr/osgi/mybin/busybox.new | head -n 3
```

Verify required applets, then swap atomically and populate `/usr/osgi/mybin/bb`:

```sh
for a in ash awk sed date ping httpd tar grep sleep ifconfig route pidof hexdump usleep; do
  /usr/osgi/mybin/busybox.new --list | grep -qx "$a" && echo "OK: $a" || echo "MISSING: $a"
done

mv -f /usr/osgi/mybin/busybox.new /usr/osgi/mybin/busybox
mkdir -p /usr/osgi/mybin/bb.new
for a in $(/usr/osgi/mybin/busybox --list); do
  ln -s /usr/osgi/mybin/busybox "/usr/osgi/mybin/bb.new/$a"
done
rm -rf /usr/osgi/mybin/bb && mv /usr/osgi/mybin/bb.new /usr/osgi/mybin/bb

```

Why `/usr/osgi/mybin/bb`: CGI scripts put it first in `PATH` to get `1.26.2` applets (`ash`, `date`, `tar`, `httpd`), while `/etc/profile` leaves it at the end so vendor boot scripts keep stock `/bin/*`.

### 3. Place `sshd` and unpack `overlay.tar.gz`

Generate ssh_host_{rsa,ecdsa,ed25519}_key (either on your PC first or after copying the sshd to router then using ssh-keygen), copy them with your static sshd into `/usr/osgi/mybin/ssh/`, back up the stock hook, then unpack:

```sh
[ -f /usr/osgi/mybin/remote_ctrl_client.bak ] || cp /usr/osgi/remote_ctl/remote_ctrl_client /usr/osgi/mybin/remote_ctrl_client.bak

wget http://<PC_IP>:8000/overlay.tar.gz -O /usr/osgi/mybin/overlay.tar.gz
/bin/tar -xzf /usr/osgi/mybin/overlay.tar.gz -C /
rm -f /usr/osgi/mybin/overlay.tar.gz
chmod 600 /usr/osgi/mybin/ssh/ssh_host_*_key
chmod +x /usr/osgi/remote_ctl/remote_ctrl_client /usr/osgi/mybin/ssh/start.sh /usr/osgi/mybin/ssh/sshd /usr/osgi/mybin/www/cgi-bin/*

```

## Values to Edit for Your LAN

- `/usr/osgi/mybin/ssh/start.sh`: `GW` (main router), `DNS`, and fallback timezone.
- `/usr/osgi/mybin/tz.conf`: POSIX `TZ` string (signs are inverted, e.g. `UTC+5:45` is `NPT-5:45`).
- `/usr/osgi/mybin/www/cgi-bin/api`: replace the Pi-hole v6 `192.168.1.2/api/stats/summary` URL with your host. If Pi-hole returns `401`, disable API auth on a trusted LAN (`sudo pihole-FTL --config webserver.api.pwhash ""`) or ignore the card (`UNREACHABLE`).
- `/usr/osgi/mybin/www/index.html`: add or reorder `<option>` entries in `#sel-tz` if needed.

## Start and Verify

```sh
/usr/osgi/mybin/ssh/start.sh &
QUERY_STRING="tab=overview" /usr/osgi/mybin/www/cgi-bin/api
QUERY_STRING="tab=wireless" /usr/osgi/mybin/www/cgi-bin/api
```

Open `http://<AP_IP>:8081`. After a cold reboot, wait ~2 minutes and check `route -n`, `brctl show`, and `cat /etc/resolv.conf`.

## Quirks & Limits

- **No auth / CSRF on port `8081`:** Built for a solo dumb AP behind a main router. Do not expose it.
- **`NoForwarding=1` is not guest VLAN isolation:** Blocks wireless client-to-client on that VAP only; wired LAN, gateway, and Pi-hole stay reachable while bridged in `br0`.
- **Keep `CMCCAdmin`:** Do not rename `Account_Entry0 username`; stock Boa checks can break.
- **2.4 GHz (`MT7592`) while `APOn=0`:** `tcapi commit WLan_Common` may skip regenerating `/etc/Wireless/RT2860AP/RT2860AP.dat` until the radio is enabled.
- **BusyBox `awk` / `tr`:** Never put \000 in an awk regex (truncates compilation and empties strings). For stock /bin/tr, avoid - ranges (tr is not in this busybox-mips build, so bb/tr does not exist).
- **Timezone:** Stock `/bin/date` prints UTC; use `/usr/osgi/mybin/bb/date` with `TZ=...`.
- **No per-client Wi-Fi table:** `iwpriv rai0 get_mac_table` / `get_mac_table_ex` and `/proc/tc3162/sta_info` are stripped/stubbed; use `Radio Stats` (`iwpriv rai0 stat`).
- **Armed vendor behavior:** `loop_detect` mutes a looped LAN port for `300s`, and holding Reset can still restore `192.168.1.1` + DHCP ON even when `/usr/osgi/mybin` survives.
- **WPS stays off:** `ctrl` pins `WPSConfMode=0`.
- **NAND wear:** UBIFS wear-levels, but avoid high-frequency writes (logs, polling caches) under `/usr/osgi`—keep transient state tiny in `/tmp`.



# Story

I bought a **Youhua PT939G** for a simple job: sit on a shelf as a **5 GHz dumb AP** (`192.168.1.250`). OpenWrt doesn't support this specific variant from Youhua, EcoNet `EN751221` (`MIPS 34Kc`, 4 threads), **512 MB RAM**, **256 MB SPI NAND**, stuck on big-endian Linux `2.6.36`.

<p align="center">
  <img src="pt939g.webp" height="320" alt="Youhua PT939G">
</p>


Digging through the [Manuals+ PT939G guide](https://manuals.plus/ae/1005007374972911) turned up a vendor Telnet toggle (on the stock 192.168.1.1 IP):

```text
http://192.168.1.1/cgi-bin/abcdidfope94e0934jiewru8ew414.cgi
```

One browser hit opened Telnet. Inside, the layout was better than expected. `/` (`mtdblock6`) and `/usr/local` (`mtdblock8`, an `openjdk` image) were read-only squashfs, but `/usr/osgi` (`ubi0_0` on `mtd9`) was writable UBIFS with about **100 MB free** perhaps leftover space for China Mobile's OSGi/Java plugins that I had no use for.

The kernel is rather old `uname -a`:

```text
Linux YHTC 2.6.36 #7 SMP Mon Dec 18 07:10:51 CST 2017 mips unknown
```

So I went with statically linked big-endian MIPS binaries—**OpenSSH 7.1p1** (`OpenSSL 1.0.2d`, MIPS32r2, from [darkerego/mips-binaries](https://github.com/darkerego/mips-binaries/tree/master/openssh "darkerego/mips-binaries openssh folder")) and **BusyBox 1.26.2** (MIPS32) in `/usr/osgi/mybin/`. On firmware this old, you can't count on matching shared libraries being there, and static builds avoid that whole mess (kernel syscalls still have to match, though). With no normal `init` hooks to edit, persistence meant finding something stock boot already ran. That turned out to be `/usr/osgi/remote_ctl/remote_ctrl_client` (backed up first; nothing in `/etc`, `/userfs`, or `/usr/osgi` names it in plain text, so the caller is compiled in):

```text
0000000 7f45 4c46 0102 0100 0000 0000 0000 0000
0000010 0002 0008 0000 0001 0040 10f0 0000 0034
```

Those first bytes double as a target spec: `7f45 4c46` (ELF), `01 02` (32-bit big-endian), `0002` (non-PIE executable), `0008` (MIPS) and `e_flags` `70001007` further down pins it as **MIPS32r2** (CPIC). Convenient confirmation of what toolchain binaries belong here, and easy to evict since the kernel's `execve()` doesn't care if an ELF becomes a two-line script:

```sh
#!/bin/sh
/usr/osgi/mybin/ssh/start.sh &
```

That gave me a clean boot path. `start.sh` seeds `/etc/shadow` if missing, swaps interactive logins from the stripped stock `/bin/sh` (symlinked to vendor `busybox`) into BusyBox `1.26.2`'s `ash` via `/etc/profile` (guarded with `MY_ASH_DONE=1`), writes /etc/TZ from tz.conf (defaulting to NPT-5:45), and starts `sshd` on `:22` and `httpd` on `:8081`. 

The piece that made reboots reliable is `net_settle &`. It waits up to 30 seconds for `br0` to get an IP, clears stale default routes, sets `192.168.1.1` as the default gateway (plus DNS), and syncs `rai1..3` and `ra1..3` against `tcapi` so only `EnableSSID=1` interfaces stay up and bridged.

Diffing `tcapi` against the stock Boa UI showed why that mattered. The 5 GHz `MT7612E` supports 4 MBSSIDs (`BssidNum=4`), yet Boa clamps `WebSsidNum=1` and hides `rai1..3`. With 2.4 GHz off 2.4 GHz (`MT7592`, `APOn=0`), WLan_Common commits may skip regenerating `RT2860AP.dat` until the radio is enabled, and disabled VAPs don't stay cleanly out of `br0` on their own.

So Boa stayed on `:8080` as a fallback, and BusyBox `httpd` took `:8081` (`http://5g.lan:8081`). It exposes all 4 SSIDs per band, blocks me from disabling 5 GHz or `rai0`, and pulls stats from the [**OpenStick**](https://github.com/Basistiy/openstick-installer) in the USB port running **Pi-hole v6** (`192.168.1.2`). Not bad for leftover OSGi flash!


<p align="center">
  <img src="fetch.png" height="520px" alt="fetch">
</p>

