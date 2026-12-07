#!/bin/bash

# L2TP/IPSec VPN setup script for bastion host
# Based on SiraSight reference project

set -eo pipefail

IPSEC_PSK='${IPSEC_PSK}'
VPN_PASSWORD='${VPN_PASSWORD}'
VPC_CIDR='${VPC_CIDR}'
VPN_USER=vpnuser

# Calculate DNS server from VPC CIDR (AWS DNS is always VPC base + 2)
# e.g., 10.1.0.0/16 -> 10.1.0.2
VPC_BASE=$(echo "$VPC_CIDR" | cut -d'/' -f1)
VPC_OCTETS=($(echo "$VPC_BASE" | tr '.' ' '))
PRIMARY_DNS="$${VPC_OCTETS[0]}.$${VPC_OCTETS[1]}.0.2"

L2TP_VIRTUAL_IP=10.0.5.1
L2TP_DHCP_CIDR=10.0.5.0/24
L2TP_DHCP_BEGIN=10.0.5.2
L2TP_DHCP_END=10.0.5.100

# Retrieve IP addresses from metadata
SERVER_PRIVATE_IP=$(curl -s http://169.254.169.254/latest/meta-data/local-ipv4)
SERVER_PUBLIC_IP=$(curl -s http://169.254.169.254/latest/meta-data/public-ipv4)

function if-yum-repo-exist () {
    [[ "$(yum repolist "$${1:?}" | awk 'END {print $NF}')" > 0 ]]
}

function amazon-linux-extra-safe () {
    repo=$${1:?}
    if type amazon-linux-extras >/dev/null 2>&1; then
        if ! if-yum-repo-exist "$repo"; then
            echo "Installing repo: $repo..."
            amazon-linux-extras install -y "$repo"
        fi
    else
        echo 'amazon-linux-extras: not found, continuing' >&2
    fi
}

# Install docker
amazon-linux-extra-safe docker
amazon-linux-extra-safe postgresql14

service docker start
usermod -a -G docker ec2-user

# Install EPEL
amazon-linux-extra-safe epel

# Install openswan
echo 'Installing openswan...'
yum install -y --enablerepo=epel openswan

# Install xl2tpd
echo 'Installing xl2tpd...'
yum install -y --enablerepo=epel xl2tpd

# Configure IPSec
echo 'Configuring /etc/ipsec.conf...'
cat > /etc/ipsec.conf <<EOF
version 2.0

config setup
	virtual_private=%v4:$VPC_CIDR
	protostack=netkey
	interfaces=%defaultroute

conn vpnpsk
	auto=add
	left=$SERVER_PRIVATE_IP
	leftsubnet=$SERVER_PRIVATE_IP/32
	leftnexthop=%defaultroute
	leftprotoport=17/1701
	rightprotoport=17/%any
	right=%any
	authby=secret
	pfs=no
	type=transport
	dpddelay=30
	dpdtimeout=30
	dpdaction=restart

conn L2TP-PSK-NAT
	rightsubnet=vhost:%priv
	also=L2TP-PSK-noNAT

conn L2TP-PSK-noNAT
	authby=secret
	pfs=no
	auto=add
	keyingtries=3
	rekey=no
	ikelifetime=8h
	keylife=1h
	type=transport
	left=$SERVER_PRIVATE_IP
	leftprotoport=17/1701
	right=%any
	rightprotoport=17/%any
	dpddelay=10
	dpdtimeout=90
	dpdaction=clear
	sha2-truncbug=no
EOF

# Configure IPSec secrets
echo 'Configuring /etc/ipsec.secrets...'
cat > /etc/ipsec.secrets <<EOF
%any %any : PSK "$IPSEC_PSK"
EOF
chmod 600 /etc/ipsec.secrets

# Configure xl2tpd
echo 'Configuring /etc/xl2tpd/xl2tpd.conf...'
cat > /etc/xl2tpd/xl2tpd.conf <<EOF
[global]
port = 1701

debug avp = yes
debug network = yes
debug state = yes
debug tunnel = yes

[lns default]
ip range = $L2TP_DHCP_BEGIN-$L2TP_DHCP_END
local ip = $L2TP_VIRTUAL_IP
require chap = yes
refuse pap = yes
require authentication = yes
name = l2tpd
ppp debug = yes
pppoptfile = /etc/ppp/options.xl2tpd
length bit = yes
EOF

# Configure PPP options
echo 'Configuring /etc/ppp/options.xl2tpd...'
cat > /etc/ppp/options.xl2tpd <<EOF
ipcp-accept-local
ipcp-accept-remote
ms-dns $PRIMARY_DNS
noccp
proxyarp
nodefaultroute
require-mschap-v2
auth
idle 1800
mtu 1280
mru 1280
connect-delay 5000
lcp-echo-interval 30
lcp-echo-failure 4
debug
EOF

# Configure CHAP secrets
echo 'Configuring /etc/ppp/chap-secrets...'
cat > /etc/ppp/chap-secrets <<EOF
# Secrets for authentication using CHAP
# client	server	secret			IP addresses
$VPN_USER	l2tpd   $VPN_PASSWORD   *
EOF
chmod 600 /etc/ppp/chap-secrets

function sysctl-write-and-save () {
    local key=$${1%%=*}
    local value=$${1#*=}
    sed -i "/^$key = /d" /etc/sysctl.conf
    sysctl -w "$key=$value" | tee -a /etc/sysctl.conf
}

# Configure sysctl settings for IPsec VPN
cat > /etc/sysctl.d/99-vpn.conf <<EOF
# IP forwarding
net.ipv4.ip_forward = 1

# Disable ICMP redirects (required for IPsec)
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.default.accept_redirects = 0
net.ipv4.conf.default.send_redirects = 0
net.ipv4.conf.eth0.accept_redirects = 0
net.ipv4.conf.eth0.send_redirects = 0

# Disable rp_filter (reverse path filtering) - required for IPsec
net.ipv4.conf.all.rp_filter = 0
net.ipv4.conf.default.rp_filter = 0
net.ipv4.conf.eth0.rp_filter = 0
EOF

# Apply sysctl settings
sysctl -p /etc/sysctl.d/99-vpn.conf

# Configure iptables
iptables -P INPUT ACCEPT
iptables -P FORWARD ACCEPT
iptables -P OUTPUT ACCEPT
iptables -t nat -F
iptables -t mangle -F
iptables -F
iptables -X

# Masquerade only traffic going to the internet, NOT to VPC-internal destinations.
# This preserves VPN client source IPs (10.0.5.x) for VPC resources like RDS/OpenSearch,
# allowing security group rules based on VPN CIDR to work correctly.
iptables -t nat -A POSTROUTING -s $L2TP_DHCP_CIDR -d $VPC_CIDR -o eth0 -j RETURN
iptables -t nat -A POSTROUTING -o eth0 -j MASQUERADE

if ! service iptables status >/dev/null 2>&1; then
    echo 'Installing iptables-services...'
    yum install -y iptables-services
fi

service iptables save

# Start services
echo 'Restarting xl2tpd service...'
systemctl restart xl2tpd.service

echo 'Restarting ipsec service...'
systemctl restart ipsec.service

# Verify IPSec
echo 'Verifying IPSec...'
ipsec verify || :

# Enable services on boot
echo 'Updating chkconfig...'
chkconfig ipsec on
chkconfig xl2tpd on

echo 'VPN setup complete'
exit 0
