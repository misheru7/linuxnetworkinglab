#!/bin/bash
# netinfo.sh
# Author: Mishelle Nunez
# Purpose: Dump network information for this server to the screen AND to a
#          dated text file, so whoever looks after the server has one report
#          with everything about how its networking is set up right now.
# Works on: Ubuntu (acmeserver) and Rocky Linux (Red Hat based)
# Usage:    sudo ./netinfo.sh
#           (sudo is needed to read the network config files and to see
#            which program owns each open port)
# Output:   ~/netinfo_reports/YYYY-MM-DD_mishelle-nunez_network-info-dump.txt
#           in the home folder of the user who ran it

# ---------- Settings ----------

# Who ran the script. With sudo, $USER is root, so use SUDO_USER instead.
REAL_USER="${SUDO_USER:-$USER}"
# That user's home folder (looked up so it works on both servers)
REAL_HOME=$(getent passwd "$REAL_USER" | cut -d: -f6)

# Report folder and file name: date, my name and the purpose (lab requirement)
REPORT_DIR="$REAL_HOME/netinfo_reports"
REPORT_FILE="$REPORT_DIR/$(date +%Y-%m-%d)_mishelle-nunez_network-info-dump.txt"

# Website used for the DNS and path tests
TEST_SITE="google.com"

# ---------- Helper functions ----------

# Prints a section title so the report is easy to scan
section() {
    echo
    echo "=================================================="
    echo " $1"
    echo "=================================================="
}

# Prints the command first, then runs it. If the program is not installed,
# it says so instead of showing an error. This way the report also shows
# exactly which commands were used to get each piece of information.
run() {
    echo
    echo "\$ $*"
    if command -v "$1" > /dev/null 2>&1; then
        "$@" 2>&1
    else
        echo "($1 is not installed on this server)"
    fi
}

# ---------- Checks before starting ----------

# Stop if not run with sudo, since some sections need root
if [ "$EUID" -ne 0 ]; then
    echo "Please run this with sudo:  sudo ./netinfo.sh"
    exit 1
fi

# Find out which Linux this is (os-release exists on Ubuntu and Rocky)
# shellcheck source=/dev/null
. /etc/os-release

# Make the report folder if it does not exist yet
mkdir -p "$REPORT_DIR"

# ---------- The report ----------
# Everything inside the braces goes to the screen AND the file (tee).
{
    section "NETWORK INFO DUMP"
    echo "Report made:  $(date)"
    echo "Made by:      $REAL_USER"
    echo "Report file:  $REPORT_FILE"

    section "1. SYSTEM INFO"
    run hostname
    echo
    echo "Operating system: $PRETTY_NAME"
    run uname -r
    run uptime -p

    section "2. INTERFACES AND IP ADDRESSES"
    # Short view first: one line per interface with its state and IPs
    run ip -br address
    # Full view with MAC addresses, IPv6 and more
    run ip address
    # Older command suggested in class (from the net-tools package)
    run ifconfig

    section "3. ROUTING AND DEFAULT GATEWAY"
    run ip route
    # Older version of the same info (net-tools)
    run route -n

    section "4. DNS SETTINGS"
    # Shows the DNS server(s) the system is really using
    run resolvectl status
    run cat /etc/resolv.conf
    run cat /etc/hosts

    section "5. WHERE THE NETWORK CONFIG LIVES"
    if [ "$ID" = "ubuntu" ] || [ "$ID" = "debian" ]; then
        echo "This server uses netplan + systemd-networkd."
        echo "Config folder: /etc/netplan/"
        run ls -l /etc/netplan/
        # Show every netplan file
        for f in /etc/netplan/*.yaml; do
            run cat "$f"
        done
        run networkctl
    else
        echo "This server uses NetworkManager."
        echo "Config folder: /etc/NetworkManager/system-connections/"
        run ls -l /etc/NetworkManager/system-connections/
        run nmcli device status
        run nmcli connection show
    fi

    section "6. NEIGHBORS (ARP TABLE)"
    # Other devices this server has talked to on the local network
    run ip neigh
    run arp -n

    section "7. OPEN PORTS AND LISTENING SERVICES"
    run ss -tulpn

    section "8. FIREWALL STATUS"
    if [ "$ID" = "ubuntu" ] || [ "$ID" = "debian" ]; then
        run ufw status verbose
    else
        run firewall-cmd --state
        run firewall-cmd --list-all
    fi

    section "9. CONNECTIVITY TESTS"
    # Find the default gateway from the routing table
    GATEWAY=$(ip route | awk '/^default/ {print $3; exit}')
    echo "Default gateway: $GATEWAY"
    run ping -c 2 "$GATEWAY"
    # Internet by IP address (Google's public DNS server)
    run ping -c 2 8.8.8.8
    # Internet by name, which also tests DNS
    run ping -c 2 "$TEST_SITE"
    # Look the name up directly with the DNS tools suggested in class
    run dig "$TEST_SITE" +short
    run nslookup "$TEST_SITE"

    section "10. PATH TO $TEST_SITE"
    # traceroute -I uses ping style (ICMP) probes, which get through the
    # VirtualBox NAT network. tracepath's probes get no replies there, so it
    # is only used as a backup and is stopped after 30 seconds.
    # -n skips name lookups, -m 15 stops after 15 hops, -w 2 waits 2 seconds
    if command -v traceroute > /dev/null 2>&1; then
        run traceroute -I -n -m 15 -w 2 "$TEST_SITE"
    else
        run timeout 30 tracepath -n -m 15 "$TEST_SITE"
    fi

    section "END OF REPORT"
} 2>&1 | tee "$REPORT_FILE"

# The file was made by root, so hand it back to the user who ran the script
chown -R "$REAL_USER": "$REPORT_DIR"

echo
echo "Report saved to: $REPORT_FILE"
