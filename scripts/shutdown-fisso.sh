#!/bin/bash
set -euo pipefail

docker exec tailscale tailscale ssh root@fedora-fisso -- shutdown -h now
echo "Comando di spegnimento inviato a fedora-fisso"
