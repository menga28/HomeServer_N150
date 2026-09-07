#!/bin/bash
set -euo pipefail

MAC="60:cf:84:cc:48:0e"
IFACE="enp1s0"

wakeonlan -i 192.168.3.255 "$MAC"
echo "Magic packet inviato a $MAC su $IFACE (broadcast 192.168.3.255)"
