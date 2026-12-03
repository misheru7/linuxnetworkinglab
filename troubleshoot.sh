#!/bin/bash
# troubleshoot.sh
# Author: Mishelle Nunez
# Purpose: Interactive network troubleshooting helper. It asks which kind of
#          server you are on (Ubuntu or Rocky Linux), then gives troubleshooting
#          steps for that server and can run the safe check commands for you.
# Covers:  no internet connectivity, setting a static IP, DNS checks, and a
#          trace to a common website.
# Usage:   ./troubleshoot.sh
#          (no sudo needed: it only runs read-only checks. Commands that change
#           settings are only shown, never run, so nothing breaks by accident.)
# Structure: read for input, if/then/else and case statements for choices,
#            and a while loop for the menu (from Intro to Linux).

# Website used for the trace and DNS tests unless you type a different one
DEFAULT_SITE="www.wikipedia.org"

# ---------- Helper functions ----------

# Prints a line so each part of the output is easy to see
line() {
    echo "--------------------------------------------------"
}

# Asks "Run these checks now? (Y/N)" and returns success if the answer is Y
ask_to_run() {
    echo
    read -r -p "Run these checks now? (Y/N): " answer
    # Accept y or Y
    if [ "$answer" = "Y" ] || [ "$answer" = "y" ]; then
        return 0
    else
        echo "Skipped. You can type the commands above yourself."
        return 1
    fi
}

# Shows a command, then runs it (only used for safe, read-only checks)
show_and_run() {
    echo
    echo "\$ $*"
    "$@" 2>&1
}

# Finds the network card and gateway the server is using right now
find_network() {
    IFACE=$(ip route | awk '/^default/ {print $5; exit}')
    GATEWAY=$(ip route | awk '/^default/ {print $3; exit}')
    # If there is no default route, fall back to the first non loopback card
    if [ -z "$IFACE" ]; then
        IFACE=$(ip -br link | awk '$1 != "lo" {print $1; exit}')
        GATEWAY="(none found)"
    fi
}

# ---------- Troubleshooting topics ----------

# 1. No internet: works up the layers from the cable to DNS
no_internet() {
    line
    echo "NO INTERNET CONNECTIVITY"
    line
    echo "Work from the bottom up. The first step that fails is where the problem is."
    echo
    echo "1. Is the network card up?            ip -br link"
    echo "2. Does it have an IP address?        ip -br address"
    echo "3. Is there a default gateway?        ip route"
    echo "4. Can I reach the gateway?           ping -c 2 $GATEWAY"
    echo "5. Can I reach the internet by IP?    ping -c 2 8.8.8.8"
    echo "6. Can I reach it by name (DNS)?      ping -c 2 google.com"
    echo
    echo "If step 5 works but step 6 fails, it is a DNS problem (option 3 in the menu)."
    echo "Also ask: what changed since this server last worked?"
    echo

    # The fix depends on which server this is
    if [ "$SERVER" = "ubuntu" ]; then
        echo "Fixes to try on Ubuntu (netplan + systemd-networkd):"
        echo "  Check the config file:    sudo cat /etc/netplan/*.yaml"
        echo "  Re-apply the config:      sudo netplan apply"
        echo "  Restart networking:       sudo systemctl restart systemd-networkd"
        echo "  See interface status:     networkctl status $IFACE"
    else
        echo "Fixes to try on Rocky Linux (NetworkManager):"
        echo "  See connection status:    nmcli device status"
        echo "  Bring the connection up:  sudo nmcli connection up $IFACE"
        echo "  Restart networking:       sudo systemctl restart NetworkManager"
        echo "  Check the logs:           journalctl -u NetworkManager -n 20"
    fi
    echo "  In VirtualBox: check Settings > Network that the adapter is enabled"
    echo "  and the cable is connected (Advanced > Cable Connected)."

    if ask_to_run; then
        show_and_run ip -br link
        show_and_run ip -br address
        show_and_run ip route
        show_and_run ping -c 2 "$GATEWAY"
        show_and_run ping -c 2 8.8.8.8
        show_and_run ping -c 2 google.com
    fi
}

# 2. Static IP: shows how to set one on each server (shown only, not run)
static_ip() {
    line
    echo "SETTING A STATIC IP ADDRESS"
    line
    echo "Your card is $IFACE and your gateway is $GATEWAY."
    echo "The example uses 10.0.2.20, which fits the VirtualBox NAT network."
    echo "Change the numbers to match your own network before using it."
    echo

    if [ "$SERVER" = "ubuntu" ]; then
        echo "On Ubuntu, edit the netplan file:  sudo nano /etc/netplan/00-installer-config.yaml"
        echo "Replace dhcp4: true with something like this (spacing matters in YAML):"
        echo
        cat << EOF
network:
  version: 2
  ethernets:
    $IFACE:
      dhcp4: false
      addresses:
        - 10.0.2.20/24
      routes:
        - to: default
          via: $GATEWAY
      nameservers:
        addresses: [8.8.8.8, 1.1.1.1]
EOF
        echo
        echo "Then test it with:   sudo netplan try"
        echo "(netplan try undoes the change after 120 seconds unless you press Enter,"
        echo " so a mistake will not lock you out.)"
    else
        echo "On Rocky Linux, use nmcli (one command, then bring the connection back up):"
        echo
        echo "  sudo nmcli connection modify $IFACE ipv4.method manual \\"
        echo "      ipv4.addresses 10.0.2.20/24 ipv4.gateway $GATEWAY \\"
        echo "      ipv4.dns \"8.8.8.8 1.1.1.1\""
        echo "  sudo nmcli connection up $IFACE"
        echo
        echo "To go back to DHCP:  sudo nmcli connection modify $IFACE ipv4.method auto"
        echo "                     (then clear the address and gateway and bring it up again)"
    fi
    echo
    echo "Afterward, check it with:  ip -br address  and  ip route"
}

# 3. DNS checks: where DNS is set and whether names resolve
dns_checks() {
    line
    echo "DNS CHECKS"
    line
    if [ "$SERVER" = "ubuntu" ]; then
        echo "Ubuntu uses systemd-resolved. /etc/resolv.conf points to 127.0.0.53,"
        echo "which passes lookups on to the real DNS server."
        echo "  See the real DNS servers:  resolvectl status"
        echo "  Clear the DNS cache:       sudo resolvectl flush-caches"
    else
        echo "Rocky Linux gets DNS from NetworkManager and writes it to /etc/resolv.conf."
        echo "  See the DNS servers:       nmcli device show $IFACE | grep DNS"
        echo "  Change them:               sudo nmcli connection modify $IFACE ipv4.dns \"8.8.8.8\""
    fi
    echo
    echo "On both servers:"
    echo "  Look up a name:              dig $DEFAULT_SITE +short"
    echo "  Ask Google's DNS directly:   dig @8.8.8.8 $DEFAULT_SITE +short"
    echo "  If the second works but the first fails, your DNS server is the problem."

    if ask_to_run; then
        show_and_run cat /etc/resolv.conf
        if [ "$SERVER" = "ubuntu" ]; then
            show_and_run resolvectl status "$IFACE"
        else
            show_and_run nmcli device show "$IFACE"
        fi
        show_and_run dig "$DEFAULT_SITE" +short
        show_and_run dig @8.8.8.8 "$DEFAULT_SITE" +short
    fi
}

# 4. Trace the path to a website the user picks
trace_path() {
    line
    echo "TRACE THE PATH TO A WEBSITE"
    line
    read -r -p "Website to trace (press Enter for $DEFAULT_SITE): " site
    # Use the default if nothing was typed
    if [ -z "$site" ]; then
        site="$DEFAULT_SITE"
    fi
    echo
    echo "Each line is one router (hop) between this server and $site."
    echo "* * * means that hop did not answer, which is normal behind VirtualBox NAT."
    # traceroute -I gets through VirtualBox NAT, so use it when it is installed
    if command -v traceroute > /dev/null 2>&1; then
        echo "traceroute -I needs sudo, so you may be asked for your password."
        show_and_run sudo traceroute -I -n -m 15 -w 2 "$site"
    else
        echo "traceroute is not installed, so using tracepath (stops after 30 seconds)."
        if [ "$SERVER" = "ubuntu" ]; then
            echo "Install traceroute with:  sudo apt install traceroute"
        else
            echo "Install traceroute with:  sudo dnf install traceroute"
        fi
        show_and_run timeout 30 tracepath -n -m 15 "$site"
    fi
}

# ---------- Start ----------

find_network

echo
line
echo " NETWORK TROUBLESHOOTER"
line

# Tell the user what this server looks like, as a hint for the first question
# shellcheck source=/dev/null
. /etc/os-release
echo "This server reports: $PRETTY_NAME"
echo

# Ask which server version this is (lab requirement)
echo "Which server are you on?"
echo "  1) Ubuntu (Debian based)"
echo "  2) Rocky Linux (Red Hat based)"
read -r -p "Enter 1 or 2: " choice

case "$choice" in
    1) SERVER="ubuntu" ;;
    2) SERVER="rocky" ;;
    *)
        echo "That was not 1 or 2, so I will stop here. Run it again to retry."
        exit 1
        ;;
esac

# Warn if the answer does not match what the server says it is
if [ "$SERVER" = "ubuntu" ] && [ "$ID" != "ubuntu" ]; then
    echo "Note: you picked Ubuntu, but this server says it is $NAME."
elif [ "$SERVER" = "rocky" ] && [ "$ID" = "ubuntu" ]; then
    echo "Note: you picked Rocky Linux, but this server says it is Ubuntu."
fi

# Main menu: keeps coming back until the user picks Quit
while true; do
    echo
    line
    echo "What do you need help with? ($SERVER, card $IFACE)"
    echo "  1) No internet connectivity"
    echo "  2) Setting a static IP address"
    echo "  3) DNS checks"
    echo "  4) Trace the path to a website"
    echo "  5) Quit"
    read -r -p "Enter 1 to 5: " topic

    case "$topic" in
        1) no_internet ;;
        2) static_ip ;;
        3) dns_checks ;;
        4) trace_path ;;
        5) echo "Goodbye."; exit 0 ;;
        *) echo "Please enter a number from 1 to 5." ;;
    esac
done
