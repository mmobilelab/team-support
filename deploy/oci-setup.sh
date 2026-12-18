#!/usr/bin/env bash
# Team Support (M Mobile Lab): create the free Oracle VM running the RustDesk ID/relay server.
# Run in OCI Cloud Shell:  curl -fsSL https://raw.githubusercontent.com/mmobilelab/team-support/master/deploy/oci-setup.sh | bash
set -euo pipefail
RAW=https://raw.githubusercontent.com/mmobilelab/team-support/master/deploy
C="${OCI_TENANCY:?run this in OCI Cloud Shell}"
NAME=team-support
SHAPE=VM.Standard.E2.1.Micro
KEY=~/.ssh/team_support

say() { printf '\n== %s\n' "$*"; }

[ -f "$KEY" ] || ssh-keygen -q -t rsa -b 4096 -N "" -f "$KEY" -C team-support

ID=$(oci compute instance list -c "$C" --display-name "$NAME" --lifecycle-state RUNNING --query 'data[0].id' --raw-output 2>/dev/null || true)
if [ -z "$ID" ] || [ "$ID" = "null" ]; then
  say "Network"
  VCN=$(oci network vcn list -c "$C" --display-name "$NAME-vcn" --query 'data[0].id' --raw-output 2>/dev/null || true)
  if [ -z "$VCN" ] || [ "$VCN" = "null" ]; then
    VCN=$(oci network vcn create -c "$C" --cidr-blocks '["10.0.0.0/16"]' --display-name "$NAME-vcn" --dns-label tsvcn \
          --wait-for-state AVAILABLE --query data.id --raw-output)
    IGW=$(oci network internet-gateway create -c "$C" --vcn-id "$VCN" --is-enabled true --display-name "$NAME-igw" \
          --wait-for-state AVAILABLE --query data.id --raw-output)
    RT=$(oci network vcn get --vcn-id "$VCN" --query 'data."default-route-table-id"' --raw-output)
    oci network route-table update --rt-id "$RT" --force \
      --route-rules "[{\"destination\":\"0.0.0.0/0\",\"destinationType\":\"CIDR_BLOCK\",\"networkEntityId\":\"$IGW\"}]" >/dev/null
    SL=$(oci network vcn get --vcn-id "$VCN" --query 'data."default-security-list-id"' --raw-output)
    oci network security-list update --security-list-id "$SL" --force \
      --egress-security-rules '[{"destination":"0.0.0.0/0","protocol":"all","isStateless":false}]' \
      --ingress-security-rules '[
        {"source":"0.0.0.0/0","protocol":"6","isStateless":false,"tcpOptions":{"destinationPortRange":{"min":22,"max":22}}},
        {"source":"0.0.0.0/0","protocol":"6","isStateless":false,"tcpOptions":{"destinationPortRange":{"min":21115,"max":21117}}},
        {"source":"0.0.0.0/0","protocol":"17","isStateless":false,"udpOptions":{"destinationPortRange":{"min":21116,"max":21116}}},
        {"source":"0.0.0.0/0","protocol":"1","isStateless":false,"icmpOptions":{"type":3,"code":4}}]' >/dev/null
  fi
  SUBNET=$(oci network subnet list -c "$C" --vcn-id "$VCN" --display-name "$NAME-subnet" --query 'data[0].id' --raw-output 2>/dev/null || true)
  if [ -z "$SUBNET" ] || [ "$SUBNET" = "null" ]; then
    SUBNET=$(oci network subnet create -c "$C" --vcn-id "$VCN" --cidr-block 10.0.0.0/24 --display-name "$NAME-subnet" \
             --dns-label tssub --wait-for-state AVAILABLE --query data.id --raw-output)
  fi

  say "Server (Always Free $SHAPE, Ubuntu 24.04)"
  IMG=$(oci compute image list -c "$C" --operating-system "Canonical Ubuntu" --operating-system-version "24.04" \
        --shape "$SHAPE" --sort-by TIMECREATED --sort-order DESC --query 'data[0].id' --raw-output)
  curl -fsSL "$RAW/oci-cloud-init.yaml" -o ~/ts-cloud-init.yaml
  ID=""
  for AD in $(oci iam availability-domain list -c "$C" --query 'data[].name' --raw-output | tr -d '[]",'); do
    ID=$(oci compute instance launch -c "$C" --availability-domain "$AD" --shape "$SHAPE" --image-id "$IMG" \
         --subnet-id "$SUBNET" --assign-public-ip true --display-name "$NAME" \
         --ssh-authorized-keys-file "$KEY.pub" --user-data-file ~/ts-cloud-init.yaml \
         --wait-for-state RUNNING --query data.id --raw-output 2>/tmp/ts-launch.err) && break
    echo "  $AD: $(grep -o '"message": "[^"]*' /tmp/ts-launch.err | head -1 | cut -d'"' -f4)"
    ID=""
  done
  [ -n "$ID" ] || { echo "No capacity for $SHAPE right now. Run the same command again later."; exit 1; }
fi

IP=$(oci compute instance list-vnics --instance-id "$ID" --query 'data[0]."public-ip"' --raw-output)
say "Waiting for RustDesk to start on $IP (about 3 minutes)"
PUB=""
for i in $(seq 1 40); do
  PUB=$(ssh -n -q -o StrictHostKeyChecking=accept-new -o ConnectTimeout=5 -i "$KEY" "ubuntu@$IP" \
        'sudo cat /opt/team-support/data/id_ed25519.pub 2>/dev/null' 2>/dev/null || true)
  [ -n "$PUB" ] && break
  sleep 10
done
[ -n "$PUB" ] || { echo "Server is up at $IP but the key isn't ready yet. Run the same command again in a few minutes."; exit 1; }

say "DONE"
echo "TEAM_SUPPORT_IP=$IP"
echo "TEAM_SUPPORT_KEY=$PUB"
