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
