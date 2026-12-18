#!/usr/bin/env bash
# Run in OCI Cloud Shell: opens 80/443 on the VCN security list, then sets up nginx + Let's Encrypt on the VM.
set -euo pipefail
RAW=https://raw.githubusercontent.com/mmobilelab/team-support/master/deploy
C="${OCI_TENANCY:?run this in OCI Cloud Shell}"
IP="${1:?usage: web-client.sh <server-ip> [domain] [email]}"
DOMAIN="${2:-ts.simpleaccessms.com}"
EMAIL="${3:-support@mobile-lab.org}"

VCN=$(oci network vcn list -c "$C" --display-name team-support-vcn --query 'data[0].id' --raw-output)
SL=$(oci network vcn get --vcn-id "$VCN" --query 'data."default-security-list-id"' --raw-output)
oci network security-list get --security-list-id "$SL" --query 'data."ingress-security-rules"' > /tmp/ts-ingress.json
python3 - <<'PY'
import json
r=json.load(open('/tmp/ts-ingress.json'))
have={(x.get('tcp-options') or {}).get('destination-port-range',{}).get('min') for x in r if x.get('protocol')=='6'}
def conv(x):
    o={'source':x['source'],'protocol':x['protocol'],'isStateless':x.get('is-stateless',False)}
    t=x.get('tcp-options'); u=x.get('udp-options'); i=x.get('icmp-options')
    if t: o['tcpOptions']={'destinationPortRange':{'min':t['destination-port-range']['min'],'max':t['destination-port-range']['max']}}
    if u: o['udpOptions']={'destinationPortRange':{'min':u['destination-port-range']['min'],'max':u['destination-port-range']['max']}}
    if i: o['icmpOptions']={k:v for k,v in {'type':i.get('type'),'code':i.get('code')}.items() if v is not None}
    return o
out=[conv(x) for x in r]
for p in (80,443):
    if p not in have:
        out.append({'source':'0.0.0.0/0','protocol':'6','isStateless':False,'tcpOptions':{'destinationPortRange':{'min':p,'max':p}}})
json.dump(out,open('/tmp/ts-ingress-new.json','w'))
print('rules:',len(out))
PY
oci network security-list update --security-list-id "$SL" --force --ingress-security-rules file:///tmp/ts-ingress-new.json >/dev/null
echo "Oracle firewall: 80/443 open"

curl -fsSL "$RAW/web-client-vm.sh" -o /tmp/web-client-vm.sh
scp -q -o StrictHostKeyChecking=accept-new -i ~/.ssh/team_support /tmp/web-client-vm.sh "ubuntu@$IP:/tmp/web-client-vm.sh"
ssh -n -i ~/.ssh/team_support "ubuntu@$IP" "sudo bash /tmp/web-client-vm.sh $DOMAIN $EMAIL" 2>&1 | tail -8
